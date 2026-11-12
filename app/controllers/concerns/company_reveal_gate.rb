# Lo que dirección abre al staff sin acceso total en dos pasos (CompanyReveal):
#
# - Con las compañías cerradas (User#company_hidden?) no entran a las compañías ni a las compañías auxiliares. El
#   consejero tampoco a la lista del staff, las fichas ajenas, la búsqueda, las capacitaciones ni el escáner (ahí
#   saldría su compañero(a)), y va a «Mi compañía», que se la muestra en cifras.
# - Con los jóvenes cerrados (User#jovenes_hidden?, también mientras las compañías lo estén) no entran a la lista de
#   jóvenes, sus fichas, el Conteo, los cuartos, las sugerencias de compañía ni enfermería (salvo quien la atiende).
#
# Los enlaces del menú siguen ahí: al tocarlos avisan que todavía no está abierto (NavigationHelper#nav_lock).
module CompanyRevealGate
  extend ActiveSupport::Concern

  HIDDEN_NOTICE = "Dirección todavía no abre las compañías: por ahora ves la tuya en cifras.".freeze
  STAFF_HIDDEN_NOTICE = "Dirección todavía no abre las compañías: hasta entonces solo las ve el acceso total.".freeze
  JOVENES_HIDDEN_NOTICE = "Dirección todavía no abre los jóvenes: podrás verlos cuando te dé acceso.".freeze

  private
    # El tutorial (?practica=1) recorre la compañía y el conteo con jóvenes de práctica: ahí no hay nadie real.
    def company_hidden_here?
      Current.user&.company_hidden? && !practice_mode?
    end

    def jovenes_hidden_here?
      Current.user&.jovenes_hidden? && !practice_mode?
    end

    def require_company_revealed!
      return unless company_hidden_here?

      if Current.user.participant.consejero?
        redirect_to my_company_path, alert: HIDDEN_NOTICE
      else
        redirect_to dashboard_path, alert: STAFF_HIDDEN_NOTICE
      end
    end

    # El consejero vuelve a su compañía (en cifras si también están cerradas las compañías); el resto, a su inicio.
    def require_jovenes_revealed!
      return unless jovenes_hidden_here?
      return require_company_revealed! if company_hidden_here?

      redirect_to(Current.user.participant.consejero? ? my_company_path : dashboard_path, alert: JOVENES_HIDDEN_NOTICE)
    end

    # Lo que solo se le cierra al consejero: ahí no hay jóvenes, pero sí quién es su compañero(a).
    def require_counselor_company_revealed!
      require_company_revealed! if Current.user&.counselor_company_hidden?
    end

    # Una ficha: la de un joven espera a los jóvenes; la de otro del staff, para el consejero, a las compañías
    # (podría ser su compañero(a)).
    def require_participant_revealed!(participant)
      if participant.joven?
        require_jovenes_revealed!
      elsif Current.user&.participant&.consejero?
        require_company_revealed!
      end
    end

    # Enfermería sigue con quien la atiende (enfermería y el acceso total). El resto del staff, con los jóvenes
    # cerrados, no entra: el tablero, las fichas y el buscador de «lo llevo» dicen quién es de qué compañía.
    def require_infirmary_revealed!
      require_jovenes_revealed! unless can_operate_infirmary?
    end

    # El joven, hasta que se finaliza el registro (User#company_coming_soon?): su «Mi compañía» dice «Próximamente».
    def require_joven_company_open!
      redirect_to my_company_path, alert: "Tu compañía se abre cuando termine el registro." if Current.user&.company_coming_soon?
    end
end
