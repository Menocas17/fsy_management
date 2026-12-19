# Subir las compañías desde un Excel, en la misma pantalla de la carga masiva. Dos archivos posibles:
#   - Solo compañías (CompanyImporter): Número, Compañía auxiliar y Comedor, una fila por compañía.
#   - Las compañías con sus jóvenes (CompanyRosterImporter): el archivo de la Iglesia con la compañía de cada
#     joven. Crea las compañías que falten, hace entrar a quien no estaba y le pone su compañía a todos;
#     deja un informe como la carga de jóvenes.
# Se distinguen solos: si el archivo trae nombre y apellido, es el de jóvenes.
class CompanyImportsController < ApplicationController
  before_action :require_staffing_import!

  def create
    return redirect_to(new_participant_import_path(tipo: "companias"), alert: "Elige un archivo para cargar.") if params[:file].blank?
    return import_roster if CompanyRosterImporter.roster?(params[:file])

    @result = CompanyImporter.new(params[:file]).call
    unless @result.fatal
      record_audit!(category: :companias, action: "imported", target: nil,
                    summary: "Cargó compañías desde «#{params[:file].original_filename}»: #{@result.summary.downcase}")
    end
    return redirect_to(new_participant_import_path(tipo: "companias"), notice: "#{@result.summary}.") if @result.fatal.nil? && @result.errors.empty?

    render_form(@result.fatal || "#{@result.summary}. Algunas filas no entraron: abajo dice por qué.")
  end

  private
    def import_roster
      importer = CompanyRosterImporter.new(params[:file], uploaded_by: Current.user.participant).call
      return render_form(importer.fatal) if importer.fatal

      summary = importer.summary
      record_audit!(category: :companias, action: "imported", target: nil,
                    summary: "Cargó las compañías con sus jóvenes desde «#{importer.import.filename}»: #{summary.to_s.downcase_first}")
      notice = "#{summary.to_s.upcase_first}."
      notice += " #{summary.unlisted} #{summary.unlisted == 1 ? "joven del sistema no viene" : "jóvenes del sistema no vienen"} en el archivo: se quedan como estaban." if summary.unlisted.positive?
      redirect_to participant_import_path(importer.import), notice: notice
    end

    def render_form(alert)
      @tab = "companias"
      @imports = ParticipantImport.recent.limit(10)
      flash.now[:alert] = alert
      render "participant_imports/new", status: :unprocessable_entity
    end

    def require_staffing_import!
      redirect_to dashboard_path, alert: "Las compañías las carga quien tiene acceso total" unless can_import_staffing?
    end
end
