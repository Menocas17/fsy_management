class DashboardsController < ApplicationController
  allow_jovenes

  # Quienes cuidan jóvenes (pasan el Conteo, llevan a enfermería): su inicio de la semana es su noche.
  CARER_ROLES = %w[consejero auxiliar consejero_asistente].freeze

  def show
    @dashboard = DashboardFacade.new(user: Current.user)
    # En el modo simple el teléfono ve un inicio corto; el panel entero queda en la computadora.
    @simple = helpers.simple_mode?
    # «Preparación del evento»: para la coordinación, hasta que termina la semana del FSY.
    # La semana del FSY: «Ahora» arriba y, para consejeros y auxiliares, su noche en vez de las gráficas.
    @event_week = helpers.event_week?
    # Con los jóvenes cerrados (CompanyReveal) no hay Conteo ni nombres de jóvenes que mostrar: el inicio de siempre.
    @carer_week = @event_week && CARER_ROLES.include?(Current.user.participant&.rol) && !Current.user.jovenes_hidden?
    @show_readiness = helpers.can_view_event_readiness? && Date.current <= Rails.configuration.x.agenda_end_on
  end
end
