# Los enlaces públicos de los obispos (BishopLink): uno por barrio, con fecha de vencimiento. Se copian desde
# aquí para mandarlos, y se revocan si se comparten donde no debían. Solo acceso total.
class BishopLinksController < ApplicationController
  before_action :require_bishop_forms_manager!

  def index
    @links = BishopLink.recent.to_a
    @counts = DocumentSubmission.group(:bishop_link_id, :status).count
    @link = BishopLink.new(expires_on: default_expiry)
  end

  def create
    @link = BishopLink.new(link_params.merge(created_by_name: actor_name))
    if @link.save
      record_audit!(category: :participantes, action: "created", target: nil,
                    summary: "Creó el enlace de documentos de identidad para #{@link.place_label}")
      redirect_to bishop_links_path(anchor: "enlace-#{@link.id}"), notice: "Enlace listo: cópialo y mándalo al obispo."
    else
      @links = BishopLink.recent.to_a
      @counts = DocumentSubmission.group(:bishop_link_id, :status).count
      flash.now[:alert] = @link.errors.full_messages.to_sentence
      render :index, status: :unprocessable_entity
    end
  end

  # Cambiar qué pide un enlace ya mandado (el obispo ve el cambio la próxima vez que abre el formulario).
  def update
    link = BishopLink.find(params[:id])
    link.requests = params.dig(:bishop_link, :requests)
    if link.requests_changed? && link.save
      record_audit!(category: :participantes, action: "updated", target: nil,
                    summary: "Cambió el enlace de documentos de identidad de #{link.place_label}: ahora pide #{link.requests_label.downcase}")
      redirect_to bishop_links_path(anchor: "enlace-#{link.id}"), notice: "Listo: el enlace de #{link.ward_label} ahora pide #{link.requests_label.downcase}."
    else
      redirect_to bishop_links_path(anchor: "enlace-#{link.id}")
    end
  rescue ArgumentError
    redirect_to bishop_links_path, alert: "Elige qué pide el enlace."
  end

  def revoke
    link = BishopLink.find(params[:id])
    link.revoke!
    record_audit!(category: :participantes, action: "voided", target: nil,
                  summary: "Revocó el enlace de documentos de identidad de #{link.place_label}")
    redirect_to bishop_links_path, notice: "Enlace revocado: ya no abre el formulario."
  end

  private
    def link_params
      params.require(:bishop_link).permit(:ward, :bishop_name, :expires_on, :requests)
    end

    # Hasta el día antes de que empiece el staff: después ya no hay tiempo de revisar.
    def default_expiry
      [ (Rails.configuration.x.staff_start_on || 30.days.from_now.to_date) - 1, Date.current + 7 ].max
    end

    def actor_name
      Current.real_user&.participant&.full_name || "Administrador del sistema"
    end
end
