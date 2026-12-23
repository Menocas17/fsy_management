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
