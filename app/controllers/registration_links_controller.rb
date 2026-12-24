class RegistrationLinksController < ApplicationController
  before_action :require_registration_links_manager!
  before_action :set_link, only: %i[revoke poster]

  def index
    load_index
    @link = RegistrationLink.new(expires_on: default_expiry, rol: @roles.first)
  end

  def create
    @link = RegistrationLink.new(link_params.merge(created_by_name: actor_name))
    @link.errors.add(:rol, "no lo puedes elegir") unless roles.include?(@link.rol)
    if @link.errors.none? && @link.save
      record_audit!(category: :participantes, action: "created", target: nil,
                    summary: "Creó el enlace de autorregistro «#{@link.display_title}» (#{@link.audience_label})")
      redirect_to registration_links_path(anchor: "enlace-#{@link.id}"),
                  notice: @link.for_joven? ? "Enlace listo: imprime su QR o cópialo." : "Enlace listo: cópialo y mándalo."
    else
      load_index
      flash.now[:alert] = @link.errors.full_messages.to_sentence
      render :index, status: :unprocessable_entity
    end
  end

  def revoke
    @link.revoke!
    record_audit!(category: :participantes, action: "voided", target: nil,
                  summary: "Revocó el enlace de autorregistro «#{@link.display_title}»")
    redirect_to registration_links_path, notice: "Enlace revocado: ya no abre el formulario."
  end

  def poster
    pdf = RegistrationPosterReport.new(@link, url: self_registration_form_url(@link.token)).render
    send_data pdf, filename: "autorregistro-#{@link.display_title.parameterize}.pdf", type: "application/pdf", disposition: "inline"
  end

  private
    def roles
      @roles ||= RegistrationLink.roles_for(Current.user)
    end

    def load_index
      @roles = roles
      @links = RegistrationLink.where(rol: roles).includes(:logistics_area).recent.to_a
      @counts = SelfRegistration.where(registration_link_id: @links.map(&:id)).group(:registration_link_id, :status).count
      @areas = LogisticsArea.order(:name).to_a
    end

    def set_link
      @link = RegistrationLink.where(rol: roles).find(params[:id])
    end

    def link_params
      params.require(:registration_link).permit(:rol, :logistics_area_id, :title, :expires_on)
    end

    def default_expiry
      [ Rails.configuration.x.event_start_on || 30.days.from_now.to_date, Date.current + 7 ].max
    end

    def actor_name
      Current.real_user&.participant&.full_name || "Administrador del sistema"
    end
end
