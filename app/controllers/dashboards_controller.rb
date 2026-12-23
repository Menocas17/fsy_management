class DashboardsController < ApplicationController
  allow_jovenes


  def show
    @event_week = helpers.event_week?
    # Durante la semana la cifra del Conteo es la lista que esta persona pasa esta noche.
    @dashboard = DashboardFacade.new(user: Current.user, night_lists: (own_night_attendance_lists if @event_week))
    # En el modo simple el teléfono ve un inicio corto; el panel entero queda en la computadora.
    @simple = helpers.simple_mode?
    # «Preparación del evento»: para la coordinación, hasta que termina la semana del FSY.
    @show_readiness = helpers.can_view_event_readiness? && Date.current <= Rails.configuration.x.agenda_end_on
  end
end
