module PracticeMode
  extend ActiveSupport::Concern

  included do
    helper_method :practice_mode?, :practice_link_params
    before_action :discard_practice_write, if: -> { params[:tutorial_practice].present? && !request.get? }
  end

  private
    def practice_mode?
      params[:practica] == "1" && practice_company.present?
    end

    def practice_company
      return @practice_company if defined?(@practice_company)

      @practice_company = Current.user&.participant&.practice_company
    end

    def practice_participant(id)
      return unless practice_mode?

      Participant.practice_jovenes_for(practice_company).find { |participant| participant.id == id.to_s }
    end

    def practice_link_params(participant)
      participant&.practice? ? { practica: "1" } : {}
    end

    def discard_practice_write
      redirect_back_or_to dashboard_path, notice: "Práctica del tutorial: no se guardó nada."
    end
end
