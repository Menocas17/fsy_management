class CheckinsController < ApplicationController
  include StakeWardFilter

  VOID_REASONS = { "otra_persona" => "No era la persona", "escaneo_incorrecto" => "Escaneo incorrecto", "otro" => "Otro" }.freeze
  RECENT_LIMIT = 10
  MAX_BATCH = 200

  before_action :require_checkin_access!
  before_action :require_scan_manager!, only: %i[finish reopen]
  before_action :set_mode, except: %i[finish reopen]
  helper_method :recent_stream, :scan_params, :progress_stream, :progress_locals

  def index
    if @training.nil? && !@staff && (active = ScanWindow.active)
      if (training = ScanWindow.active_training)
        return redirect_to checkins_path(training_id: training.id, volver: helpers.safe_return_to(nil))
      elsif active.staff_arrival?
        return redirect_to checkins_path(registro: "staff", volver: helpers.safe_return_to(nil))
      end
    end

    @expected = expected_count
    @registered = registered_count
    @recent = registrations.limit(RECENT_LIMIT)
  end

  def registered
    records = registrations
    records = records.joins(:participant).merge(Participant.search_full_name(params[:query])) if params[:query].present?
    records = records.where(participants: stake_ward_params) if filter_stake
    @pagy, @records = pagy(records, limit: 25)
  end

  def roster
    return render json: { error: @window.closed_reason }, status: :forbidden unless @window.open?

    people = helpers.preload_thumbs(expected_scope.includes(:company, :logistics_area).order(:first_name, :last_name).to_a)
    already = registered_ids

    render json: {
      mode: @mode, generated_at: Time.current.iso8601,
      people: people.map { |person| card(person).merge(arrived: already.include?(person.id)) }
    }
  end

  def create
    scans = Array(params[:checkins]).first(MAX_BATCH).select { |scan| scan.respond_to?(:key?) }
    results = scans.map { |scan| scan[:kind] == "void" ? void(scan) : register(scan) }
    broadcast_staff_progress if (@training || @staff) && results.any? { |result| %w[registered voided].include?(result[:status]) }

    render json: { results: results, arrived: registered_count, total: expected_count }
  end

  def finish
    unless CompanyReveal.open_to_jovenes?
      CompanyReveal.open_to_jovenes!
      record_audit!(category: :registro, action: "registro_finished", target: nil,
                    summary: "Finalizó el registro de llegadas: los jóvenes ya ven su compañía")
      sender = Current.user.participant
      CompanyReveal.announce_to_jovenes!(sender: sender, sender_name: sender&.full_name || "Logística")
    end
    redirect_to helpers.safe_return_to(checkins_path), notice: "Registro finalizado: los jóvenes ya ven su compañía y les llegó el aviso."
  end

  def reopen
    if CompanyReveal.open_to_jovenes?
      CompanyReveal.close_to_jovenes!
      record_audit!(category: :registro, action: "registro_reopened", target: nil,
                    summary: "Reabrió el registro de llegadas: los jóvenes vuelven a ver «Próximamente» en su compañía")
    end
    redirect_to helpers.safe_return_to(checkins_path), notice: "Registro reabierto: los jóvenes vuelven a ver «Próximamente»."
  end

  private
    def require_scan_manager!
      redirect_to checkins_path, alert: "Solo el director de logística o dirección finalizan el registro." unless Current.user.scan_manager?
    end

    def set_mode
      @training = Training.find_by(id: params[:training_id]) if params[:training_id].present?
      @staff = @training.nil? && params[:registro] == "staff"
      @mode = @training ? "training" : (@staff ? "staff" : "arrival")
      @window = @training ? ScanWindow.for(@training) : (@staff ? ScanWindow.staff_arrival : ScanWindow.arrival)
    end

    def scan_params
      { training_id: @training&.id, registro: ("staff" if @staff) }.compact
    end

    def expected_scope
      @training ? Training.expected : (@staff ? Participant.staff : Participant.joven)
    end

    def expected_count
      expected_scope.coming.count
    end

    def records_scope
      @training ? @training.attendances : Checkin.joins(:participant).merge(expected_scope)
    end

    def registered_count
      records_scope.joins(:participant).count
    end

    def registered_ids
      records_scope.pluck(:participant_id).to_set
    end

    def recent_stream
      @training ? [ @training, :checkins ] : (@staff ? :staff_checkins : :arrival_checkins)
    end

    def progress_stream
      @training ? [ @training, :staff_progress ] : :staff_arrival_progress
    end

    def broadcast_recent(record)
      Turbo::StreamsChannel.broadcast_prepend_later_to(recent_stream, target: "recent_checkins",
                                                       partial: "checkins/record", locals: { record: record, voidable: true })
    end

    def broadcast_staff_progress
      Turbo::StreamsChannel.broadcast_replace_later_to(progress_stream, target: "staff_progress",
                                                       partial: "checkins/staff_progress", locals: progress_locals)
    end

    def progress_locals
      if @training
        { title: "Avance de la capacitación", name: @training.name, groups: @training.progress, memory_key: "training-#{@training.id}" }
      else
        { title: "Avance de la llegada del staff", name: "Llegada del staff", groups: StaffProgress.staff_arrival, memory_key: "staff-arrival" }
      end
    end

    def registrations
      records_scope.joins(:participant).recent.includes(participant: :company)
    end

    def register(scan)
      # Cuenta la hora del escaneo: lo tomado sin señal mientras estaba activo entra aunque llegue después.
      return { client_token: scan[:client_token], status: "closed" } unless @window.open?(parse_time(scan[:recorded_at]))

      participant = expected_scope.includes(:company).find_by_badge(scan[:participant_id])
      return { client_token: scan[:client_token], status: "unknown" } if participant.nil?

      record, status = record_for(participant, scan)
      confirm_attendance(participant) if status == :registered && @mode == "arrival" && participant.not_coming?
      broadcast_recent(record) if status == :registered

      { client_token: scan[:client_token], status: status.to_s, participant: card(participant),
        recorded_at: record&.recorded_at&.iso8601 }
    end

    def confirm_attendance(participant)
      return unless participant.answer_event_attendance!("confirmada", by: "Registro de llegadas")

      record_audit!(category: :participantes, action: "updated", target: participant,
                    summary: "#{participant.event_attendance_summary}: llegó al evento")
    end

    def void(scan)
      reason = VOID_REASONS[scan[:reason].to_s]
      return { client_token: scan[:client_token], status: "invalid" } if reason.nil?

      records = records_scope
      record = if scan[:record_id].present?
        records.find_by(id: scan[:record_id])
      elsif scan[:target_token].present?
        records.find_by(client_token: scan[:target_token])
      end
      return { client_token: scan[:client_token], status: "void_missing" } if record.nil?

      participant = record.participant
      detail = scan[:detail].to_s.squish.first(300).presence
      record.destroy!
      Turbo::StreamsChannel.broadcast_remove_to(recent_stream, target: helpers.dom_id(record))
      record_audit!(category: :registro, action: "voided", target: participant,
                    summary: "Anuló #{@training ? "la asistencia a #{@training.name}" : "la llegada"} de #{participant.full_name} " \
                             "(#{[ reason, detail ].compact.join(": ")})")

      { client_token: scan[:client_token], status: "voided", participant_id: participant.id }
    end

    def record_for(participant, scan)
      attributes = {
        participant: participant,
        recorded_by: Current.user&.participant,
        recorded_at: parse_time(scan[:recorded_at]),
        source: scan[:source] == "manual" ? :manual : :qr,
        client_token: scan[:client_token]
      }

      if @training
        TrainingAttendance.register(training: @training, **attributes)
      else
        Checkin.register(**attributes)
      end
    end

    def card(participant)
      {
        id: participant.id,
        name: participant.full_name,
        code: participant.code,
        company: participant.company&.name || participant.logistics_area&.name || participant.role_label,
        stake: participant.stake_name,
        gender: Participant::GENDER_LABELS[participant.gender],
        photo: helpers.participant_thumb_url(participant),
        url: participant_path(participant, from: "escaner",
                              volver: checkins_path(**scan_params, volver: helpers.safe_return_to(nil)))
      }
    end

    def parse_time(value)
      time = Time.zone.parse(value.to_s)
      time && time <= Time.current && time > 2.days.ago ? time : Time.current
    rescue ArgumentError
      Time.current
    end
end
