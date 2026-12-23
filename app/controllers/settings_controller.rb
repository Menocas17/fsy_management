class SettingsController < ApplicationController
  allow_jovenes only: %i[show simple_mode]
  before_action :require_scan_manager!, only: :scan_windows
  before_action :require_company_reveal_manager!, only: %i[company_reveal jovenes_reveal]
  before_action :require_superadmin!, only: :view_as_access
  before_action :require_tv_screen_manager!, only: :tv_screen
  # Tiene su propio aviso viendo como otro (abajo).
  skip_before_action :block_writes_while_viewing_as, only: :simple_mode

  def show
    @trainings = Training.chronological if Current.user.scan_manager?
  end

  # Activa un registro (la llegada o una capacitación) y cierra el que estaba; scan vacío los cierra todos.
  def scan_windows
    scan = params[:scan].to_s
    training = Training.find_by(id: scan.delete_prefix("training:")) if scan.start_with?("training:")
    window = scan == "arrival" ? ScanWindow.arrival : (training && ScanWindow.for(training))

    was_arrival = ScanWindow.arrival.active?
    ScanWindow.activate!(window)
    # La llegada es un paso del «Plan de apertura»: queda en Historial quién la abrió o la cerró.
    if window&.arrival? && !was_arrival
      record_audit!(category: :registro, action: "arrival_scan_opened", target: nil, summary: "Activó el registro de llegadas de los jóvenes")
    elsif was_arrival && !window&.arrival?
      record_audit!(category: :registro, action: "arrival_scan_closed", target: nil, summary: "Cerró el registro de llegadas de los jóvenes")
    end
    notice = window ? "Se activó el registro de #{training&.name || "la llegada"}." : "Se cerró el registro por escaneo."
    # Desde la pantalla del escáner (registro cerrado) se activa ahí mismo y se vuelve a ella.
    redirect_to helpers.safe_return_to(settings_path(anchor: "settings-scan")), notice: notice
  end

  # Encender o apagar el modo simple de la propia cuenta. Viendo como otro no se guarda: la cuenta es de esa persona.
  def simple_mode
    if Current.viewing_as?
      redirect_to settings_path, alert: "Viendo como otra persona no se cambia su modo simple."
    else
      Current.user.update!(simple_mode: params[:simple_mode] == "1")
      notice = Current.user.simple_mode? ? "Modo simple encendido." : "Modo simple apagado: ves el menú completo."
      redirect_to settings_path(anchor: "settings-simple"), notice: notice
    end
  end

  # Abrir o cerrar a los consejeros su compañía (CompanyReveal). Al abrirla les llega un aviso a todos.
  def company_reveal
    open = params[:abrir] == "1"
    if open != CompanyReveal.open?
      open ? CompanyReveal.open! : CompanyReveal.close!
      record_audit!(category: :companias, action: open ? "companies_opened" : "companies_closed", target: nil,
                    summary: open ? "Abrió las compañías al staff: los consejeros ven a su compañero(a) y el número de su compañía" :
                                    "Cerró las compañías y los jóvenes al staff: los consejeros solo ven su compañía en cifras")
      if open
        sender = Current.user.participant
        CompanyReveal.announce!(sender: sender, sender_name: sender&.full_name || "Dirección")
      end
    end
    notice = open ? "Compañías abiertas: los consejeros ya ven a su compañero(a) y el número de su compañía." :
                    "Compañías cerradas: los consejeros solo ven su compañía en cifras."
    redirect_to settings_path(anchor: "settings-opening"), notice: notice
  end

  # Abrir o cerrar al staff los jóvenes (CompanyReveal.jovenes_open?): va después de las compañías.
  def jovenes_reveal
    open = params[:abrir] == "1"
    if open && !CompanyReveal.open?
      return redirect_to(settings_path(anchor: "settings-opening"), alert: "Primero abre las compañías.")
    end

    if open != CompanyReveal.jovenes_open?
      open ? CompanyReveal.open_jovenes! : CompanyReveal.close_jovenes!
      record_audit!(category: :companias, action: open ? "staff_jovenes_opened" : "staff_jovenes_closed", target: nil,
                    summary: open ? "Abrió los jóvenes al staff: ven sus nombres y fichas, el Conteo y los cuartos" :
                                    "Cerró los jóvenes al staff: solo ven cuántos tiene cada compañía")
      if open
        sender = Current.user.participant
        CompanyReveal.announce_jovenes!(sender: sender, sender_name: sender&.full_name || "Dirección")
      end
    end
    notice = open ? "Jóvenes abiertos: el staff ya ve sus nombres y fichas." : "Jóvenes cerrados: el staff solo ve cuántos tiene cada compañía."
    redirect_to settings_path(anchor: "settings-opening"), notice: notice
  end

  # Prestar o quitar «Ver como» a un grupo (ViewAsAccess). Queda en Historial.
  def view_as_access
    rol = params[:rol].to_s
    return redirect_to(settings_path(anchor: "settings-view-as"), alert: "Ese grupo no existe.") unless ViewAsAccess::GROUPS.key?(rol)

    group = ViewAsAccess::GROUPS.fetch(rol)
    enabled = params[:activar] == "1"
    if enabled != ViewAsAccess.enabled?(rol)
      ViewAsAccess.set!(rol, enabled)
      record_audit!(category: :cuentas, action: "updated", target: nil,
                    summary: enabled ? "Le dio «Ver como» a: #{group}" : "Le quitó «Ver como» a: #{group}")
    end
    notice = enabled ? "#{group}: ya puede usar «Ver como»." : "#{group}: ya no puede usar «Ver como»."
    redirect_to settings_path(anchor: "settings-view-as"), notice: notice
  end

  # Crea o cambia el enlace de la pantalla para TV (TvScreen): el anterior deja de abrir.
  def tv_screen
    replacing = TvScreen.token.present?
    TvScreen.regenerate!
    record_audit!(category: :registro, action: "updated", target: nil,
                  summary: replacing ? "Cambió el enlace de la pantalla para TV: el anterior ya no abre" : "Creó el enlace de la pantalla para TV")
    notice = replacing ? "Enlace nuevo listo: el anterior ya no abre la pantalla." : "Enlace de la pantalla listo."
    redirect_to settings_path(anchor: "settings-tv"), notice: notice
  end

  private
    def require_tv_screen_manager!
      redirect_to settings_path, alert: "Solo dirección, los coordinadores y el director de logística manejan la pantalla." unless Current.user.tv_screen_manager?
    end

    def require_superadmin!
      redirect_to settings_path, alert: "Solo el superadmin presta «Ver como»." unless Current.user.superadmin?
    end

    def require_company_reveal_manager!
      redirect_to settings_path, alert: "Solo dirección y los coordinadores abren o cierran las compañías." unless Current.user.company_reveal_manager?
    end

    def require_scan_manager!
      redirect_to settings_path, alert: "Solo el director de logística o el administrador activan los registros." unless Current.user.scan_manager?
    end
end
