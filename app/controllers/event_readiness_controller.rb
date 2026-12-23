class EventReadinessController < ApplicationController
  before_action :require_event_readiness_viewer!

  def show
    @readiness = DashboardFacade.new(user: Current.user).event_readiness(fresh: true)
  end

  private
    def require_event_readiness_viewer!
      deny_unless(can_view_event_readiness?, dashboard_path, "No estás autorizado para ver la preparación del evento")
    end
end
