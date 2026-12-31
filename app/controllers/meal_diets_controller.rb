class MealDietsController < ApplicationController
  before_action :set_participant
  before_action :require_diet_edit!

  def edit
  end

  def update
    @participant.diet = params[:quitar] ? nil : params[:diet].to_s.strip.presence
    @participant.save!(validate: false)
    record_change if changed_field_labels(@participant, "medical_info" => { "diet" => "dieta" }).any?
    redirect_to helpers.safe_return_to(meal_diets_path), status: :see_other, notice: notice_text
  end

  private
    def set_participant
      @participant = Participant.find(params[:participant_id])
    end

    def require_diet_edit!
      return redirect_to(dashboard_path, alert: "Las dietas las corrige Alimentación.") unless can_edit_diet?(@participant)

      require_jovenes_revealed! if @participant.joven?
    end

    def record_change
      record_audit!(category: :participantes, action: "updated", target: @participant, summary: "#{@participant.diet ? "Actualizó" : "Quitó"} la dieta de #{@participant.full_name}")
    end

    def notice_text
      @participant.diet ? "Dieta de #{@participant.full_name} guardada." : "#{@participant.full_name} queda sin dieta especial."
    end
end
