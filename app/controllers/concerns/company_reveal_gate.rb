module CompanyRevealGate
  extend ActiveSupport::Concern

  HIDDEN_NOTICE = "Dirección todavía no abre las compañías: por ahora ves la tuya en cifras.".freeze
  STAFF_HIDDEN_NOTICE = "Dirección todavía no abre las compañías: hasta entonces solo las ve el acceso total.".freeze
  JOVENES_HIDDEN_NOTICE = "Dirección todavía no abre los jóvenes: podrás verlos cuando te dé acceso.".freeze

  private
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

    def require_jovenes_revealed!
      return unless jovenes_hidden_here?
      return require_company_revealed! if company_hidden_here?

      redirect_to(Current.user.participant.consejero? ? my_company_path : dashboard_path, alert: JOVENES_HIDDEN_NOTICE)
    end

    def require_counselor_company_revealed!
      require_company_revealed! if Current.user&.counselor_company_hidden?
    end

    def require_participant_revealed!(participant)
      if participant.joven?
        require_jovenes_revealed!
      elsif Current.user&.participant&.consejero?
        require_company_revealed!
      end
    end

    def require_infirmary_revealed!
      require_jovenes_revealed! unless can_operate_infirmary?
    end

    def require_joven_company_open!
      redirect_to my_company_path, alert: "Tu compañía se abre cuando termine el registro." if Current.user&.company_coming_soon?
    end
end
