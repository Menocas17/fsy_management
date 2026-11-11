class SessionsController < ApplicationController
  allow_jovenes
  layout "auth"
  allow_unauthenticated_access only: %i[ new create ]
  skip_before_action :block_writes_while_viewing_as, only: :destroy
  before_action :redirect_if_authenticated, only: %i[ new create ]
  # El freno a adivinar contraseñas va por cuenta (correo + IP): en el hotel todo el evento sale por la misma IP,
  # y con un solo límite por IP los jóvenes que entran a la vez el lunes se bloqueaban entre sí. Queda además un
  # tope alto por IP, contra quien pruebe muchos correos desde un mismo lugar.
  BLOCKED = -> {
    LoginAttempt.record!(email: params[:email_address], result: :blocked, request: request)
    redirect_to new_session_path, alert: "Intenta de nuevo más tarde"
  }
  rate_limit to: 10, within: 3.minutes, only: :create, name: "account", with: BLOCKED,
             by: -> { "#{request.remote_ip}:#{Digest::SHA256.hexdigest(params[:email_address].to_s.strip.downcase)}" }
  rate_limit to: 300, within: 3.minutes, only: :create, name: "ip", with: BLOCKED

  def new
  end

  def create
    # Una cuenta cuya ficha se borró no entra, aunque la contraseña sea la correcta.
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
  def redirect_if_authenticated
    redirect_to dashboard_path if authenticated?
  end
end
