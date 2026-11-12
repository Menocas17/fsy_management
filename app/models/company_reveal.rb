# Los dos interruptores de Configuración con los que dirección abre al staff sin acceso total lo que se arma antes
# del evento. Los mueven el superadmin, el matrimonio director y los coordinadores (User#company_reveal_manager?).
# Viven en AppSetting, sin tabla. El coordinador auxiliar no los espera: ve las compañías de su rama y sus jóvenes
# desde antes (User#staff_without_full_access?).
#
# - Compañías (open?): las compañías, el staff y el organigrama completo; cada consejero sabe quién es su
#   compañero(a) y el número de su compañía. Cerradas (User#company_hidden?), el consejero solo sabe que ya tiene
#   compañero(a) y ve su compañía en cifras.
# - Jóvenes (jovenes_open?): los nombres y fichas de los jóvenes, el Conteo, los cuartos y enfermería
#   (User#jovenes_hidden?). Va después: no se abre con las compañías cerradas, y cerrarlas lo cierra.
module CompanyReveal
  KEY = "companias_abiertas_a_consejeros".freeze
  JOVENES_STAFF_KEY = "jovenes_abiertos_al_staff".freeze

  def self.open?
    AppSetting[KEY] == "1"
  end

  def self.open!
    AppSetting[KEY] = "1"
    # Antes había un solo interruptor que abría todo: si nunca se movió el de los jóvenes, abrir las compañías
    # no los abre.
    AppSetting[JOVENES_STAFF_KEY] = "0" if AppSetting[JOVENES_STAFF_KEY].nil?
  end

  def self.close!
    AppSetting[KEY] = "0"
    AppSetting[JOVENES_STAFF_KEY] = "0"
  end

  # Sin valor guardado sigue al de las compañías: así quedan como estaban las que se abrieron con el interruptor único.
  def self.jovenes_open?
    open? && AppSetting[JOVENES_STAFF_KEY] != "0"
  end

  def self.open_jovenes!
    AppSetting[JOVENES_STAFF_KEY] = "1"
  end

  def self.close_jovenes!
    AppSetting[JOVENES_STAFF_KEY] = "0"
  end

  ACTIONS = %w[companies_opened companies_closed].freeze
  JOVENES_STAFF_ACTIONS = %w[staff_jovenes_opened staff_jovenes_closed].freeze

  def self.last_jovenes_staff_change
    AuditLog.where(action: JOVENES_STAFF_ACTIONS).recent.first
  end

  def self.announce_jovenes!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tus jóvenes!",
                  body: "Dirección abrió los jóvenes: ya ves sus nombres y fichas, el Conteo y los cuartos.",
                  audience: :por_roles, target_roles: %w[consejero], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end

  # Los jóvenes, aparte: no ven su compañía (número, consejeros, comedor, cuarto, compañeros) hasta que el
  # director de logística da por finalizado el registro de llegadas (CheckinsController#finish); mientras, ven
  # «Próximamente». Al finalizarlo les llega un aviso a todos.
  JOVENES_KEY = "registro_finalizado".freeze
  JOVENES_ACTIONS = %w[registro_finished registro_reopened].freeze

  def self.open_to_jovenes?
    AppSetting[JOVENES_KEY] == "1"
  end

  def self.open_to_jovenes!
    AppSetting[JOVENES_KEY] = "1"
  end

  def self.close_to_jovenes!
    AppSetting[JOVENES_KEY] = "0"
  end

  def self.last_jovenes_change
    AuditLog.where(action: JOVENES_ACTIONS).recent.first
  end

  def self.announce_to_jovenes!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tu compañía!",
                  body: "Terminó el registro: ya ves tu compañía, tus consejeros, tu comedor y tu cuarto.",
                  audience: :por_roles, target_roles: [ "joven" ], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end

  # Quién lo movió por última vez y cuándo (su entrada de Historial), para la línea de Configuración.
  def self.last_change
    AuditLog.where(action: ACTIONS).recent.first
  end

  # El aviso a todos los consejeros cuando se abre: ya pueden conocer a su compañía.
  def self.announce!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tu compañía!",
                  body: "Dirección abrió las compañías: ya ves a tu compañero(a) y el número de tu compañía.",
                  audience: :por_roles, target_roles: [ "consejero" ], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end
end
