class MealScansController < ApplicationController
  MAX_BATCH = 200

  before_action :require_meals_manager!
  before_action :set_meal
  before_action :require_scanning!, only: %i[show roster]

  after_action -> { response.headers["Cache-Control"] = "no-store" }, only: %i[roster progress]

  def show
  end

  def roster
    people = @meal.people
    people = people.staff if jovenes_hidden_here? && Meal.trial?
    people = helpers.preload_thumbs(people.includes(:company, :companies, :logistics_area).order(:first_name, :last_name).to_a)
    in_infirmary = InfirmaryVisit.outside_reserve.ongoing.where.not(admitted_at: nil).pluck(:participant_id).to_set

    render json: { people: people.map { |person| card(person).merge(infirmary: in_infirmary.include?(person.id)) }, **state }
  end

  def progress
    render json: state
  end

  def create
    scans = Array(params[:checkins]).first(MAX_BATCH).select { |scan| scan.respond_to?(:key?) }
    results = scans.map { |scan| scan[:kind] == "void" ? void(scan) : register(scan) }
    if results.any? { |result| %w[registered duplicate voided].include?(result[:status]) }
      @meal.servings_changed!
      @meal.broadcast_figures
    end
    render json: { results: results, **state }
  end

  private
    def set_meal
      @activity = Activity.category_comida.find(params[:activity_id])
      @meal = Meal.for!(@activity)
    end

    def require_meals_manager!
      return if Current.user.meals_manager?

      respond_to do |format|
        format.html { redirect_to dashboard_path, alert: "Las comidas las maneja Alimentación." }
        format.any { head :forbidden }
      end
    end

    def require_scanning!
      problem = if !MealScanning.enabled? then "El escáner de comidas está apagado: anota los entregados a mano."
      elsif !@meal.open? then "El escáner de esta comida abre a las #{SpanishDates.clock(@meal.opens_at)} de ese día y cierra a las #{SpanishDates.clock(@meal.closes_at)}."
      end
      return unless problem

      respond_to do |format|
        format.html { redirect_to meal_path(@activity), alert: problem }
        format.any { render json: { error: problem }, status: :forbidden }
      end
    end

    def state
      servings = @meal.counted_servings
      { arrived: servings.sum(:quantity), repeats: @meal.repeats_open?,
        served: servings.first_plates.where.not(participant_id: nil).pluck(:participant_id, :recorded_at).to_h.transform_values(&:iso8601) }
    end

    def register(scan)
      token = scan[:client_token].to_s.first(120)
      at = parse_time(scan[:recorded_at])
      return { client_token: token, status: "invalid" } if token.blank?
      return { client_token: token, status: "closed" } unless @meal.open?(at) && MealScanning.accepts?(at)

      guest = scan[:kind] == "guest"
      participant = @meal.people.find_by_badge(scan[:participant_id]) unless guest
      return { client_token: token, status: "unknown" } if participant.nil? && !guest

      serving = MealServing.register(meal: @meal, participant: participant, client_token: token, recorded_at: at,
                                     kind: scan[:kind].presence_in(%w[repeat to_go guest]) || "plate",
                                     quantity: guest ? scan[:quantity].to_i : 1, note: (scan[:note].to_s.first(200) if guest),
                                     recorded_by: Current.user.participant, recorded_by_name: Current.user.full_name)
      { client_token: token, status: serving.duplicate? ? "duplicate" : "registered" }
    rescue ActiveRecord::RecordInvalid
      { client_token: token, status: "invalid" }
    end

    def void(scan)
      serving = @meal.servings.find_by(scan[:record_id].present? ? { id: scan[:record_id] } : { client_token: scan[:target_token].to_s })
      return { client_token: scan[:client_token], status: "void_missing" } if serving.nil?

      serving.void!
      record_audit!(category: :comidas, action: "voided", target: serving.participant || @activity,
                    summary: "Anuló un plato de #{serving.person_name} en «#{@activity.title}» del #{SpanishDates.long(@activity.day)}")
      { client_token: scan[:client_token], status: "voided" }
    end

    def card(person)
      company = MealDiets.company(person)
      { id: person.id, name: person.full_name, code: person.code, photo: helpers.participant_thumb_url(person),
        company: (company&.name unless company_hidden_here?) || person.logistics_area&.name || person.role_label,
        hall: company&.dining_hall, diet: diet_of(person) }
    end

    def diet_of(person)
      text = person.diet.to_s.squish
      text if text.present? && Participant::MEDICAL_NONE.exclude?(text.downcase)
    end

    def parse_time(value)
      time = Time.zone.parse(value.to_s)
      time && time <= Time.current && time > 2.days.ago ? time : Time.current
    rescue ArgumentError
      Time.current
    end
end
