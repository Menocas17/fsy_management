# Preparación del evento: el detalle de lo que falta antes de que empiece. En el inicio va solo el resumen
# (dashboards/_event_readiness); aquí cada pendiente con su cifra, y cada uno abre la lista ya filtrada.
# Solo la coordinación del evento (Authorization#can_view_event_readiness?).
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
