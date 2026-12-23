class OrganigramaController < ApplicationController
  VIEWS = %w[todo logistica mi_compania].freeze
  before_action :require_joven_company_open!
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
