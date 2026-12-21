class DashboardsController < ApplicationController
  allow_jovenes

  def show
    @dashboard = DashboardFacade.new(user: Current.user)
    # En el modo simple el teléfono ve un inicio corto; el panel entero queda en la computadora.
    @simple = helpers.simple_mode?
    # «Preparación del evento»: para la coordinación, hasta que termina la semana del FSY.
    @show_readiness = helpers.can_view_event_readiness? && Date.current <= Rails.configuration.x.agenda_end_on
  end
end
