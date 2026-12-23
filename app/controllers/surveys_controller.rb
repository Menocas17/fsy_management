# Encuestas hechas en la app (Survey). Todos ven aquí las que les toca responder; acceso total y el director de
# logística (para su comité) las arman, las abren (avisa por la campana), las cierran y ven los resultados.
class SurveysController < ApplicationController
  allow_jovenes only: %i[index show]

  before_action :require_survey_manager!, only: %i[new create]
  before_action :set_survey, except: %i[index new create]
  before_action :require_manageable!, only: %i[edit update destroy publish close reopen results export]

  TABS = %w[responder gestionar].freeze
  RESULT_TABS = %w[resumen respuestas faltan].freeze

  def index
    participant = Current.user.participant
    @manager = Current.user.survey_manager?
    @tab = TABS.include?(params[:vista]) ? params[:vista] : (participant ? "responder" : "gestionar")
    @tab = "responder" unless @manager

    if @tab == "gestionar"
      @surveys = manageable_surveys.recent.to_a
      @response_counts = SurveyResponse.where(survey_id: @surveys.map(&:id)).group(:survey_id).count
    else
      surveys = Survey.for_participant(participant).order(published_at: :desc).to_a
      answered = participant ? SurveyResponse.where(participant: participant, survey_id: surveys.map(&:id)).pluck(:survey_id).to_set : Set.new
      @pending, @done = surveys.partition { |survey| survey.accepting_responses? && answered.exclude?(survey.id) }
      @answered_ids = answered
    end
  end

  def show
    participant = Current.user.participant
    @manageable = can_manage_survey?(@survey)
    unless @manageable || (participant && @survey.aimed_at?(participant) && !@survey.borrador?)
      return redirect_to surveys_path, alert: "Esa encuesta no es para ti."
    end

    @response = participant && @survey.responses.find_by(participant: participant)
    @response ||= @survey.responses.new(participant: participant)
  end

  def new
    @survey = Survey.new(audience: logistics_only? ? :por_roles : :todos, target_roles: logistics_only? ? Survey::LOGISTICS_ROLES : [])
  end

  def create
    @survey = Survey.new(survey_params)
    @survey.created_by = Current.user.participant
    @survey.created_by_name = Current.user.participant&.full_name || "Administrador del sistema"
    if @survey.save
      record_audit!(category: :encuestas, action: "created", target: @survey, summary: "Creó la encuesta «#{@survey.title}»")
      return publish if params[:publicar].present?

      redirect_to edit_survey_path(@survey), notice: "Guardada como borrador. Cuando esté lista, ábrela para que la respondan."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    @survey.assign_attributes(survey_params)
    keep_answered_types
    if @survey.save
      record_audit!(category: :encuestas, action: "updated", target: @survey, summary: "Editó la encuesta «#{@survey.title}»")
      return publish if params[:publicar].present? && @survey.borrador?

      redirect_to edit_survey_path(@survey), notice: "Cambios guardados."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @survey.destroy!
    record_audit!(category: :encuestas, action: "destroyed", target: nil, summary: "Borró la encuesta «#{@survey.title}» y sus respuestas")
    redirect_to surveys_path(vista: "gestionar"), notice: "Encuesta borrada."
  end

  def publish
    return redirect_to edit_survey_path(@survey), alert: "Agrega al menos una pregunta antes de abrirla." if @survey.fields.empty?

    @survey.publish!(by: Current.user)
    record_audit!(category: :encuestas, action: "published", target: @survey, summary: "Abrió la encuesta «#{@survey.title}» (#{@survey.audience_label.downcase})")
    redirect_to results_survey_path(@survey), notice: "Encuesta abierta: le llegó un aviso a #{@survey.audience_label.downcase}."
  end

  def close
    @survey.close!
    record_audit!(category: :encuestas, action: "closed", target: @survey, summary: "Cerró la encuesta «#{@survey.title}»")
    redirect_to results_survey_path(@survey), notice: "Encuesta cerrada: ya no recibe respuestas."
  end

  def reopen
    @survey.reopen!
    record_audit!(category: :encuestas, action: "reopened", target: @survey, summary: "Volvió a abrir la encuesta «#{@survey.title}»")
    redirect_to results_survey_path(@survey), notice: "Encuesta abierta otra vez."
  end

  def results
    @tab = RESULT_TABS.include?(params[:vista]) ? params[:vista] : "resumen"
    @expected_count = @survey.expected_respondents.count
    @responses_count = @survey.responses.count
    case @tab
    when "resumen"
      @summary = SurveySummary.new(@survey)
    when "respuestas"
      @pagy, @responses = pagy(@survey.responses.includes(:participant, uploads_attachments: :blob).order(created_at: :desc), limit: 20)
    when "faltan"
      @pagy, @missing = pagy(@survey.missing_respondents.order(:rol, :first_name, :last_name), limit: 50)
    end
  end

  # Todas las respuestas en Excel, una fila por persona y una columna por pregunta.
  def export
    workbook = SurveyWorkbook.new(@survey)
    send_data workbook.render, filename: workbook.filename, type: SurveyWorkbook::CONTENT_TYPE, disposition: "attachment"
  end

  private
    def set_survey
      @survey = Survey.find(params[:id])
    end

    def require_manageable!
      deny_unless(can_manage_survey?(@survey), surveys_path, "Esa encuesta la maneja quien la hizo o la dirección")
    end

    def manageable_surveys
      return Survey.all if Current.user.full_access?

      Survey.where(created_by_id: Current.user.participant&.id)
    end

    # El director de logística sin acceso total hace encuestas solo para su comité.
    def logistics_only?
      !Current.user.full_access?
    end

    def survey_params
      permitted = params.expect(survey: [ :title, :description, :closes_on, :audience, :fields, target_roles: [] ])
      permitted[:closes_on] = parse_date(permitted[:closes_on]) if permitted.key?(:closes_on)
      if logistics_only?
        permitted[:audience] = "por_roles"
        permitted[:target_roles] = Array(permitted[:target_roles]) & Survey::LOGISTICS_ROLES
      end
      permitted
    end

    def parse_date(value)
      return if value.blank?

      Date.strptime(value, "%d/%m/%Y") rescue (Date.iso8601(value) rescue nil)
    end

    # Una pregunta que ya tiene respuestas no cambia de tipo: lo respondido dejaría de tener sentido.
    def keep_answered_types
      return unless @survey.responses.exists?

      original = @survey.fields_was.index_by { |field| field["id"] }
      @survey.fields = @survey.fields.map do |field|
        before = original[field["id"]]
        before ? field.merge("type" => before["type"], "options" => (field["options"] if Survey::CHOICE_TYPES.include?(before["type"]))).compact : field
      end
    end
end
