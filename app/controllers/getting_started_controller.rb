class GettingStartedController < ApplicationController
  allow_jovenes

  def update
    Current.user.update_columns(app_installed_at: Time.current) if params[:installed] && Current.user.app_installed_at.nil?
    Current.user.update_columns(getting_started_hidden_at: Time.current) if params[:hidden]

    respond_to do |format|
      format.json { head :no_content }
      format.any { redirect_to dashboard_path, status: :see_other }
    end
  end
end
