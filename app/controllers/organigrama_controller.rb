class OrganigramaController < ApplicationController
  VIEWS = %w[todo logistica mi_compania].freeze
  # Con las compañías cerradas el staff sin acceso total ve solo la rama de logística, que no lleva compañías, y el
  # consejero solo la parte de arriba: dirección, coordinación, las compañías auxiliares con sus auxiliares y
  # logística, sin compañías ni consejeros (ahí estaría su compañero(a)).
  before_action :require_joven_company_open!
  # El joven ve solo la cadena de su compañía (sus consejeros, auxiliares y la dirección), no el evento entero.
  allow_jovenes

  def show
    @view = VIEWS.include?(params[:scope]) ? params[:scope] : "todo"
    @view = "mi_compania" if joven_signed_in?
    @view = "logistica" if company_hidden_here?
    @view = "arriba" if company_hidden_here? && Current.user.counselor_company_hidden?

    if @view == "mi_compania"
      @directors = Participant.director.with_attached_avatar.order(:gender, :first_name)
      @jovenes_counts = Participant.jovenes.where.not(company_id: nil).group(:company_id).count
      @my_companies = Company.where(id: my_company_ids)
                             .includes(counselors: Participant::AVATAR_PRELOAD,
                                       auxiliar_company: { auxiliars: Participant::AVATAR_PRELOAD, assistant_counselors: Participant::AVATAR_PRELOAD })
                             .by_number
    else
      # Todo el evento y la rama de logística son lo mismo para todos: van en caché con esta versión, y sus
      # datos se cargan solo si la caché no los tiene (OrganigramaHelper#load_general_organigrama).
      @organigrama_version = OrganigramaHelper.version
    end
  end

  private
    def my_company_ids
      participant = Current.user&.participant
      return [] unless participant

      case participant.rol
      when "joven"
        [ participant.company_id ].compact
      when "coordinador"
        Company.where(auxiliar_company_id: AuxiliarCompany.coordinated_by(participant).select(:id)).pluck(:id)
      when "consejero", "auxiliar", "consejero_asistente"
        participant.companies.pluck(:id) +
          Company.where(auxiliar_company_id: participant.auxiliar_companies.select(:id)).pluck(:id)
      else
        []
      end
    end
end
