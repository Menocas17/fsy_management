class Hotel::MealsController < Hotel::BaseController
  before_action :set_meal

  def show
  end

  def update
    if @meal.update(params.permit(:prepared, :leftover))
      audit("Anotó #{figure(@meal.prepared)} preparados y #{figure(@meal.leftover)} sobrantes")
      @meal.broadcast_figures
      redirect_to hotel_meal_path(@activity), status: :see_other, notice: "Guardado."
    else
      redirect_to hotel_meal_path(@activity), status: :see_other, alert: "Escribe números entre 0 y #{Meal::MAX_PLATES}."
    end
  end

  def close
    if @meal.close!(:hotel, by: Current.user.full_name, note: params[:closing_note])
      audit("Cerró por el hotel: #{helpers.meal_balance(@meal)}")
      redirect_to hotel_meal_path(@activity), status: :see_other, notice: "Cierre confirmado por el hotel."
    else
      redirect_to hotel_meal_path(@activity), status: :see_other, alert: @meal.errors.map(&:message).to_sentence
    end
  end

  private
    def set_meal
      @activity = Activity.category_comida.find(params[:id])
      Meal.for!(@activity) unless request.get? || request.head?
      @activity.reset_meal
      @meal = Meal.for(@activity)
    end

    def figure(number) = number || "sin anotar"

    def audit(summary)
      record_audit!(category: :comidas, action: "updated", target: @activity, actor_name: "#{Current.user.full_name} (hotel)",
                    summary: "#{summary}, en «#{@activity.title}» del #{SpanishDates.long(@activity.day)}")
    end
end
