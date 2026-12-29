class InfirmaryVisitsController < ApplicationController
  PERIODS = { "hoy" => "Hoy", "todas" => "Todas" }.freeze
  DISCHARGED_LIMIT = 100
  SEARCH_LIMIT = 20

  before_action :require_infirmary_viewer!
  before_action :require_infirmary_revealed!
  before_action :require_infirmary_operator!, only: %i[admit discharge]
  before_action :require_admitting_access!, only: %i[new create]
  before_action :set_visit, only: %i[admit discharge destroy]

  def index
    preload = [ :company, Participant::AVATAR_PRELOAD ]
    @inside = InfirmaryVisit.outside_reserve.adentro.includes(participant: preload).order(:admitted_at).to_a
    @arriving = InfirmaryVisit.outside_reserve.en_camino.includes(participant: preload).order(:announced_at).to_a
    @period = PERIODS.key?(params[:periodo]) ? params[:periodo] : "hoy"
    @discharged = InfirmaryVisit.outside_reserve.alta.includes(participant: preload).order(discharged_at: :desc)
    @discharged = @discharged.where(discharged_at: Time.zone.today.all_day) if @period == "hoy"
    @discharged = @discharged.limit(DISCHARGED_LIMIT)
    @attended_today = InfirmaryVisit.outside_reserve.admitted_on(Time.zone.today).count
    @attended_total = InfirmaryVisit.outside_reserve.where.not(admitted_at: nil).count
  end

  def new
    if params[:code].present?
      person = reachable_people.find_by_badge(params[:code])
      return redirect_to new_infirmary_visit_path(participant_id: person.id) if person

      flash.now[:alert] = can_operate_infirmary? ? "Ese gafete no es de nadie del evento." : "Ese gafete no es de ningún joven que puedas llevar a enfermería."
    end

    @participant = practice_participant(params[:participant_id]) || (reachable_people.find_by(id: params[:participant_id]) if params[:participant_id].present?)
    if @participant
      @visit = InfirmaryVisit.new(participant: @participant)
      @ongoing = @participant.infirmary_visits.ongoing.first
    else
      @query = params[:q].to_s.squish
      @searched = @query.length >= GlobalSearch::MIN_LENGTH
      @results = @searched ? reachable_people.search_full_name(@query).includes(:company).order(:first_name, :last_name, :id).limit(SEARCH_LIMIT).to_a : []
    end
  end

  def create
    @participant = reachable_people.find_by(id: params[:participant_id])
    return redirect_to new_infirmary_visit_path, alert: "No puedes llevar a esa persona a enfermería" if @participant.nil?

    actor = Current.user.participant
    reason, detail = visit_params.values_at(:reason, :reason_detail)
    @visit = if can_operate_infirmary?
      InfirmaryVisit.admit_directly(@participant, by: actor, reason: reason, detail: detail)
    else
      InfirmaryVisit.announce(@participant, by: actor, reason: reason, detail: detail)
    end

    if @visit.start
      name = @participant.full_name
      if @visit.adentro?
        record_audit!(category: :enfermeria, action: "created", target: @participant, summary: "Ingresó a #{name} a enfermería (#{@visit.reason_label.downcase})")
        notice = @visit.care_team.any? ? "#{name} quedó en enfermería. Se avisó a #{@visit.care_team_label}." : "#{name} quedó en enfermería."
      else
        record_audit!(category: :enfermeria, action: "created", target: @participant, summary: "Avisó que lleva a #{name} a enfermería (#{@visit.reason_label.downcase})")
        notice = "Enfermería ya sabe que llevas a #{name}. Le confirman la entrada al llegar."
      end
      redirect_to infirmary_chart_path(@participant), notice: notice
    else
      @ongoing = @participant.infirmary_visits.ongoing.first
      render :new, status: :unprocessable_entity
    end
  end

  def admit
    return redirect_to infirmary_chart_path(@visit.participant), alert: "Esa visita ya no está en camino" unless @visit.en_camino?

    unless @visit.admit!(by: Current.user.participant)
      return redirect_to infirmary_chart_path(@visit.participant), alert: "Esa visita ya no está en camino"
    end

    record_audit!(category: :enfermeria, action: "updated", target: @visit.participant,
                  summary: "Confirmó la entrada de #{@visit.participant.full_name} a enfermería")
    redirect_back_or_to infirmary_chart_path(@visit.participant), notice: [ "Entrada confirmada.", ("Se avisó a #{@visit.care_team_label}." if @visit.care_team.any?) ].compact.join(" ")
  end

  def discharge
    joven = @visit.participant
    return redirect_to infirmary_chart_path(joven), alert: "Esa visita no está abierta" unless @visit.adentro?

    if @visit.discharge(by: Current.user.participant, disposition: params[:disposition], notes: params[:discharge_notes])
      record_audit!(category: :enfermeria, action: "updated", target: joven,
                    summary: "Dio de alta a #{joven.full_name} de enfermería: #{@visit.disposition_label.downcase}")
      redirect_back_or_to infirmary_visits_path, notice: "#{joven.full_name} salió de enfermería."
    else
      redirect_back_or_to infirmary_chart_path(joven), alert: @visit.errors.full_messages.to_sentence
    end
  end

  def destroy
    joven = @visit.participant
    return redirect_to infirmary_chart_path(joven), alert: "Ese aviso ya no se puede retirar" unless can_cancel_infirmary_visit?(@visit)

    @visit.destroy!
    record_audit!(category: :enfermeria, action: "deleted", target: joven, summary: "Retiró el aviso de que llevaba a #{joven.full_name} a enfermería")
    redirect_to infirmary_visits_path, notice: "Aviso retirado."
  end

  private
    def set_visit
      @visit = InfirmaryVisit.outside_reserve.find(params[:id])
    end

    def visit_params
      params.fetch(:infirmary_visit, {}).permit(:reason, :reason_detail)
    end

    def reachable_people
      return Participant.all if can_operate_infirmary?

      Participant.jovenes.where(company_id: Current.user.participant&.care_company_ids || [])
    end

    def require_admitting_access!
      return if can_operate_infirmary? || %w[consejero auxiliar consejero_asistente].include?(Current.user.participant&.rol.to_s)

      redirect_to infirmary_visits_path, alert: "Ingresar a enfermería es de enfermería; los consejeros avisan que llevan a sus jóvenes"
    end
end
