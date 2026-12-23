# La pantalla para TV o el comedor: «Ahora», lo que sigue, la agenda del día y el avance del registro de llegada
# (TvBoard). Se abre con el enlace secreto de Configuración (TvScreen), sin iniciar sesión, y no muestra el nombre de
# nadie. tv.js trae solo el tablero cada 30 s (?tablero=1) y lo cambia en su lugar.
class TvScreensController < ApplicationController
  allow_jovenes
  allow_unauthenticated_access
  rate_limit to: 30, within: 1.minute, by: -> { request.remote_ip }, with: -> { head :too_many_requests }

  before_action :require_valid_token
  after_action :keep_link_private

  def show
    @board = TvBoard.new
    @token = params[:token]
    return render(partial: "tv_screens/board", locals: { board: @board }) if params[:tablero].present?

    render layout: "tv"
  end

  private
    def require_valid_token
      head :not_found unless TvScreen.valid?(params[:token])
    end

    def keep_link_private
      response.headers["Referrer-Policy"] = "no-referrer"
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      response.headers["Cache-Control"] = "no-store"
    end
end
