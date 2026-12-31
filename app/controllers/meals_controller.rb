class MealsController < ApplicationController
  before_action :require_meals_manager!
  before_action :set_meal, only: %i[show plan serve close repeats]

  def index
    @meals = Meal.week
    @current = @meals.find { |meal| !meal.over? }
  end

  def show
    @single_scans = @meal.persisted? ? @meal.single_scan_people : []
  end

  def diets
    @staff_only = jovenes_hidden_here?
    @diets = MealDiets.new(jovenes: !@staff_only, companies: !company_hidden_here?)
    respond_to do |format|
      format.html
      format.pdf do
        report = MealDietsReport.new(@diets)
        send_data report.render, filename: report.filename, type: "application/pdf", disposition: "inline"
      end
    end
  end

  def report
    if params[:format] == "xlsx"
      workbook = MealsWorkbook.new
      send_data workbook.render, filename: workbook.filename, type: MealsWorkbook::CONTENT_TYPE, disposition: "attachment"
    else
      report = MealsReport.new
      send_data report.render, filename: report.filename, type: "application/pdf", disposition: "inline"
    end
  end

  def plan
    reset = params[:restablecer].present?
    before = @meal.expected
    number = reset ? nil : params[:planned].to_s.strip
    return invalid_plan if !reset && number.blank?

    @meal.plan!(number: number, note: (params[:planned_note] unless reset), by: actor_name, confirm: params[:confirmar].present?)
    audit(plan_summary(before, reset))
    redirect_to meal_path(@activity), status: :see_other, notice: @meal.confirmed? ? "Confirmado: el hotel ya ve #{@meal.expected} platos." : "Guardado: el hotel ve #{@meal.expected} platos, por confirmar."
  rescue ActiveRecord::RecordInvalid
    invalid_plan
  end

  def serve
    if @meal.update(served_by_hand: params[:served_by_hand].to_s.strip.presence)
      audit(@meal.served_by_hand ? "Anotó #{@meal.served_by_hand} platos entregados en #{meal_name}" : "Volvió al conteo del escáner en #{meal_name}")
      @meal.broadcast_figures
      redirect_to meal_path(@activity, anchor: "cierre"), status: :see_other, notice: "Platos entregados guardados."
    else
      redirect_to meal_path(@activity, anchor: "cierre"), status: :see_other, alert: "Los entregados deben ser un número entre 0 y #{Meal::MAX_PLATES}."
    end
  end

  def close
    if @meal.close!(:food, by: actor_name, note: params[:closing_note])
      audit("Cerró #{meal_name} por Alimentación: #{helpers.meal_balance(@meal)}")
      redirect_to meal_path(@activity, anchor: "cierre"), status: :see_other, notice: "Cierre confirmado por Alimentación."
    else
      redirect_to meal_path(@activity, anchor: "cierre"), status: :see_other, alert: @meal.errors.map(&:message).to_sentence
    end
  end

  def repeats
    @meal.update!(repeats_open: params[:abrir] == "1")
    notice = @meal.repeats_open? ? "Repeticiones abiertas: los teléfonos ya dejan pasar dos veces." : "Repeticiones cerradas."
    redirect_to helpers.safe_return_to(meal_path(@activity)), status: :see_other, notice: notice
  end

  private
    def set_meal
      @activity = Activity.category_comida.find(params[:activity_id])
      Meal.for!(@activity) unless request.get? || request.head?
      @activity.reset_meal
      @meal = Meal.for(@activity)
    end

    def require_meals_manager!
      redirect_to dashboard_path, alert: "Las comidas las maneja Alimentación." unless Current.user.meals_manager?
    end

    def invalid_plan
      redirect_to meal_path(@activity), status: :see_other, alert: "Escribe cuántos platos se esperan: un número entre 0 y #{Meal::MAX_PLATES}."
    end

    def plan_summary(before, reset)
      return "Volvió al número de la app en #{meal_name}: #{@meal.expected} platos" if reset

      change = before == @meal.expected ? "#{@meal.expected} platos" : "de #{before} a #{@meal.expected} platos"
      "#{@meal.confirmed? ? "Confirmó" : "Cambió"} los esperados de #{meal_name}: #{change}"
    end

    def meal_name = "«#{@activity.title}» del #{SpanishDates.long(@activity.day)}"
    def actor_name = Current.user.full_name

    def audit(summary)
      record_audit!(category: :comidas, action: "updated", target: @activity, summary: summary)
    end
end
