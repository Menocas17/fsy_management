module MealDesk
  extend ActiveSupport::Concern

  MAX_BATCH = 200

  included do
    before_action :set_meal
    before_action :require_scanning!, only: %i[show roster]
    after_action -> { response.headers["Cache-Control"] = "no-store" }, only: %i[roster progress]
  end

  def show
    render "meal_scans/show"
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
      @station = station
    end

    def require_scanning!
      problem = if !MealScanning.enabled? then "El escáner de comidas está apagado: anota los entregados a mano."
      elsif !@meal.open? then "El escáner de esta comida abre a las #{SpanishDates.clock(@meal.opens_at)} de ese día y cierra a las #{SpanishDates.clock(@meal.closes_at)}."
      end
      return unless problem

      respond_to do |format|
        format.html { redirect_to meal_page, alert: problem }
        format.any { render json: { error: problem }, status: :forbidden }
      end
    end

    def state
      servings = @meal.counted_servings.where(station: station)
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

      serving = MealServing.register(meal: @meal, station: station, participant: participant, client_token: token, recorded_at: at,
                                     kind: scan[:kind].presence_in(%w[repeat to_go guest]) || "plate",
                                     quantity: guest ? scan[:quantity].to_i : 1, note: (scan[:note].to_s.first(200) if guest),
                                     recorded_by: Current.user.participant, recorded_by_name: Current.user.full_name)
      { client_token: token, status: serving.duplicate? ? "duplicate" : "registered" }
    rescue ActiveRecord::RecordInvalid
      { client_token: token, status: "invalid" }
    end

    def void(scan)
      serving = @meal.servings.where(station: station).find_by(scan[:record_id].present? ? { id: scan[:record_id] } : { client_token: scan[:target_token].to_s })
      return { client_token: scan[:client_token], status: "void_missing" } if serving.nil?

      serving.void!
      record_audit!(category: :comidas, action: "voided", target: serving.participant || @activity, actor_name: audit_name,
                    summary: "Anuló un plato de #{serving.person_name} escaneado por #{station == "hotel" ? "el hotel" : "Alimentación"} en «#{@activity.title}» del #{SpanishDates.long(@activity.day)}")
      { client_token: scan[:client_token], status: "voided" }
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
