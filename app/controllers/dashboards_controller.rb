class DashboardsController < ApplicationController
  allow_jovenes

  def show
    @event_week = helpers.event_week?
    @dashboard = DashboardFacade.new(user: Current.user, night_lists: (own_night_attendance_lists if @event_week))
    @simple = helpers.simple_mode?
    @show_readiness = helpers.can_view_event_readiness? && Date.current <= Rails.configuration.x.agenda_end_on
  end
end
