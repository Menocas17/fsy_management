class ApplicationController < ActionController::Base
  include Authentication
  include Authorization
  include Auditable
  include PracticeMode
  include ViewAsReadOnly
  include CompanyRevealGate
  include JovenAccess
  include Pagy::Method
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # Pagy keeps its own thread-local locale, separate from Rails' I18n.
  before_action { Pagy::I18n.locale = I18n.locale }
  # A dónde volver va en ?volver=; un enlace viejo con ?return_to= se sigue entendiendo.
  before_action { params[:volver] = params.delete(:return_to) if params[:return_to].present? && params[:volver].blank? }

  private
    # El service worker guarda una copia de esta respuesta para abrirla sin red (la agenda, «Mi QR», la lista del
    # Conteo): solo las que llevan este encabezado, y nunca en «Ver como», que mira con los ojos de otro.
    def allow_offline_copy
      response.set_header("X-Fsy-Offline", "1") if Current.user&.persisted? && !Current.viewing_as?
    end

    # Una dirección vieja (con el id, o con el nombre elegido de antes) lleva a la de ahora, con los mismos
    # parámetros. Es un 302, no un 301: la dirección de una compañía depende de quién la mira (Company#to_param)
    # y el navegador no debe recordar la redirección. Devuelve true si redirigió.
    def redirect_to_canonical(record, key = :id)
      return false unless request.get? || request.head?
      return false if params[key].to_s == record.to_param

      redirect_to url_for(request.query_parameters.merge(key => record.to_param, only_path: true))
      true
    end
end
