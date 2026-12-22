class ApplicationController < ActionController::Base
  include Authentication
  include Authorization
  include Auditable
  include PracticeMode
  include ViewAsReadOnly
  include CompanyRevealGate
  include JovenAccess
  include Pagy::Method
  allow_browser versions: :modern

  stale_when_importmap_changes

  before_action { Pagy::I18n.locale = I18n.locale }
  before_action { params[:volver] = params.delete(:return_to) if params[:return_to].present? && params[:volver].blank? }

  private
    def allow_offline_copy
      response.set_header("X-Fsy-Offline", "1") if Current.user&.persisted? && !Current.viewing_as?
    end

    def redirect_to_canonical(record, key = :id)
      return false unless request.get? || request.head?
      return false if params[key].to_s == record.to_param

      redirect_to url_for(request.query_parameters.merge(key => record.to_param, only_path: true))
      true
    end
end
