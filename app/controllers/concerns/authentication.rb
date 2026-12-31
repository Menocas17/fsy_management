module Authentication
  extend ActiveSupport::Concern

  HOTEL = "hotel".freeze

  included do
    before_action :require_authentication
    helper_method :authenticated?, :password_reset_emails?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    def authenticated?
      resume_session
    end

    def password_reset_emails?
      Rails.configuration.x.password_reset_emails
    end

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      return Current.session if Current.session

      Current.session = find_session_by_cookie
      Current.viewing_as = view_as_user if Current.session
      Current.session
    end

    def view_as_user
      participant_id = session[:view_as_participant_id]
      return if participant_id.blank?

      real_user = Current.session.user
      return User.hotel_stand_in if participant_id == HOTEL && real_user.view_as_allowed?

      participant = Participant.find_by(id: participant_id) if real_user.view_as_allowed?
      stand_in = User.stand_in_for(participant) if participant
      return stand_in if stand_in && (real_user.superadmin? || !stand_in.superadmin?)

      session.delete(:view_as_participant_id)
      nil
    end

    def find_session_by_cookie
      session = Session.includes(:user).find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
      return unless session

      if session.expired? || !session.user.linked?
        session.destroy
        cookies.delete(:session_id)
        return
      end

      session.seen!
      session
    end

    def request_authentication
      # El service worker sigue guardando páginas tras cerrar sesión: sin esto, la próxima entrada aterrizaba en ellas.
      return head(:unauthorized) if request.headers["X-Fsy-Warm"].present?

      # Un fetch en segundo plano (p. ej. /sin-conexion/paginas) no debe ser a donde se llega al entrar.
      session[:return_to_after_authenticating] = request.url if request.get? && request.format.html?
      redirect_to new_session_path
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || dashboard_path
    end

    def start_new_session_for(user)
      session.delete(:view_as_participant_id)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.session.destroy
      session.delete(:view_as_participant_id)
      cookies.delete(:session_id)
    end
end
