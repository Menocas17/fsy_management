class PageVisitsController < ApplicationController
  allow_jovenes only: %i[create]
  allow_hotel only: %i[create]
  before_action :require_superadmin!, except: :create
  skip_after_action :record_page_visit
  skip_before_action :block_writes_while_viewing_as, only: :create
  rate_limit to: 60, within: 1.minute, only: :create

  def index
    visits = PageVisit.recent.in_period(params[:period]).search(params[:query])
    visits = visits.where(user_id: params[:persona]) if params[:persona].present?
    if params[:ficha].present?
      @ficha = Participant.find_by(id: params[:ficha])
      visits = visits.where(participant_id: params[:ficha])
    end
    @pagy, @visits = pagy(visits, limit: 50)
    @person = User.includes(:participant).find_by(id: params[:persona]) if params[:persona].present?
    @filtered = %i[period query persona ficha].any? { |key| params[key].present? }
  end

  def create
    user = Current.real_user
    path = params[:path].to_s
    if !user.superadmin? && path.start_with?("/") && !path.start_with?("//")
      PageVisit.record(request: request, user: user, path: path, title: params[:title],
                       participant: PageVisit.participant_for_path(path))
    end
    head :no_content
  end

  private
    def require_superadmin!
      redirect_to dashboard_path, alert: "Solo el administrador del sistema ve las visitas." unless Current.user&.superadmin?
    end
end
