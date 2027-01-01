class ApplicationController < ActionController::Base
  include Authentication
  include Authorization
  include Auditable
  include PracticeMode
  include ViewAsReadOnly
  include CompanyRevealGate
  include JovenAccess
  include HotelAccess
  include Pagy::Method
  include PageVisitTracking
  # :modern pide Safari 17.2; los enlaces públicos los abren obispos y jóvenes con iPhones más viejos.
  PUBLIC_FORM_BROWSERS = { safari: 16.4, chrome: 111, firefox: 128, opera: 97, ie: false }.freeze
  class_attribute :public_form, default: false
  allow_browser versions: :modern, unless: :public_form
  allow_browser versions: PUBLIC_FORM_BROWSERS, if: :public_form

  stale_when_importmap_changes

  before_action :leave_session_untouched, if: -> { request.headers["X-Fsy-Warm"].present? }
  before_action { Pagy::I18n.locale = I18n.locale }
  before_action { params[:volver] = params.delete(:return_to) if params[:return_to].present? && params[:volver].blank? }

  private
    # La descarga en segundo plano corre junto a lo que hace la persona: si guarda la sesión, le borra el aviso pendiente.
    def leave_session_untouched
      request.session_options[:skip] = true
      flash.clear
    end

    def allow_offline_copy
      response.set_header("X-Fsy-Offline", "1") if Current.user&.persisted? && !Current.viewing_as? && !Current.user.hotel?
    end

    def redirect_to_canonical(record, key = :id)
      return false unless request.get? || request.head?
      return false if params[key].to_s == record.to_param

      redirect_to url_for(request.query_parameters.merge(key => record.to_param, only_path: true))
      true
    end
end
