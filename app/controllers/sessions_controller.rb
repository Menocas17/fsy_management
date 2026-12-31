class SessionsController < ApplicationController
  allow_jovenes
  allow_hotel
  layout "auth"
  allow_unauthenticated_access only: %i[ new create ]
  skip_before_action :block_writes_while_viewing_as, only: :destroy
  before_action :redirect_if_authenticated, only: %i[ new create ]
  EXPIRED_FORM = "Esta página había vencido y no se pudo entrar. Vuelve a escribir tu correo y tu contraseña. " \
                 "Si se repite, revisa que tu navegador acepte cookies."
  BLOCKED = -> {
    LoginAttempt.record!(email: params[:email_address], result: :blocked, request: request)
    redirect_to new_session_path, alert: "Intenta de nuevo más tarde"
  }
  rate_limit to: 10, within: 3.minutes, only: :create, name: "account", with: BLOCKED,
             by: -> { "#{request.remote_ip}:#{Digest::SHA256.hexdigest(params[:email_address].to_s.strip.downcase)}" }
  rate_limit to: 300, within: 3.minutes, only: :create, name: "ip", with: BLOCKED
  rescue_from ActionController::InvalidAuthenticityToken, with: :ask_to_sign_in_again

  def new
    # Va en la dirección y no en el flash: sin cookies, que es una de las causas, el flash tampoco llega.
    flash.now[:alert] = EXPIRED_FORM if params[:vencido].present?
  end

  def create
    if (user = User.authenticate_by(params.permit(:email_address, :password))) && user.linked?
      LoginAttempt.record!(email: params[:email_address], result: :success, request: request, user: user)
      user.signed_in!
      start_new_session_for user
      redirect_to after_authentication_url
    else
      LoginAttempt.record!(email: params[:email_address], result: :failed, request: request,
                           user: User.find_by(email_address: params[:email_address].to_s.strip.downcase))
      redirect_to new_session_path, alert: "Intenta otro correo o contraseña"
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end

  private
  def ask_to_sign_in_again(error)
    raise error unless action_name == "create"

    redirect_to new_session_path(vencido: 1)
  end

  def redirect_if_authenticated
    redirect_to dashboard_path if authenticated?
  end
end
