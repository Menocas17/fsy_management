class BishopFormsController < ApplicationController
  allow_unauthenticated_access
  allow_jovenes
  self.public_form = true
  layout "auth"

  rate_limit to: 60, within: 10.minutes, only: :create, name: "link",
             by: -> { Digest::SHA256.hexdigest(params[:token].to_s) },
             with: -> { redirect_to bishop_form_path(params[:token]), alert: "Son muchos envíos seguidos: espera unos minutos y sigue." }
  rate_limit to: 200, within: 10.minutes, only: :create, name: "ip",
             with: -> { redirect_to bishop_form_path(params[:token]), alert: "Son muchos envíos seguidos: espera unos minutos y sigue." }

  before_action :set_link
  rate_limit to: 300, within: 10.minutes, only: :attendance, name: "attendance",
             with: -> { head :too_many_requests }
  rate_limit to: 400, within: 10.minutes, only: %i[progress status], name: "poll",
             with: -> { head :too_many_requests }

  def progress
    version = progress_version
    return head :no_content if params[:v].to_s == version

    load_form
    response.set_header("X-Progress-Version", version)
    render partial: "bishop_forms/progress", locals: progress_locals
  end

  def attendance
    joven = @link.jovenes.find(params[:joven])
    return head :unprocessable_entity unless Participant.event_attendances.key?(params[:asistencia])

    return head :conflict if params[:asistencia] == "no_asistira" && joven.arrived?

    source = "Enlace de #{@link.ward_label}"
    if joven.answer_event_attendance!(params[:asistencia], by: source)
      AuditLog.create!(actor_name: source, action: "updated", category: :participantes, summary: joven.event_attendance_summary,
                       target_type: "Participant", target_id: joven.id, target_name: joven.full_name)
    end

    load_form
    render partial: "bishop_forms/progress", locals: progress_locals
  end

  def status
    joven = @link.jovenes.find_by(id: params[:joven])
    other = joven && others_since(joven.id, seen_at)
    render json: { otro: other.present?, hora: other && I18n.l(other.created_at, format: "%H:%M") }
  end

  def show
    @submission = DocumentSubmission.new(document_type: :cedula)
    load_form
    @submission.participant_id = @jovenes.find { |joven| joven.id == params[:joven] }&.id
    @submission.includes_document = document_needed?(@submission.participant_id)
  end

  def create
    return redirect_to bishop_form_path(@link.token), alert: "Este enlace es solo para confirmar la asistencia." if @link.asks_solo_asistencia?

    @submission = @link.submissions.new(submission_params)
    @submission.participant = @link.jovenes.find_by(id: params.dig(:submission, :participant_id)) if params.dig(:submission, :participant_id).present?
    @submission.typed_name = @submission.typed_birth_date = nil if @submission.participant
    # Lo que se pide lo decide el servidor, no lo que llegue en el formulario.
    @submission.includes_document = @link.document_needed_for?(@submission.participant)
    @submission.portrait = nil unless @link.asks_portrait?
    unless @link.asks_permits?
      @submission.registration_form = nil
      @submission.authorization = nil
    end
    @submission.includes_document = false if @submission.permits_attached? && identity_left_blank?
    if @submission.participant && @link.nothing_needed_for?(@submission.participant)
      @submission.errors.add(:base, "#{@submission.participant.full_name} ya tiene todo en su ficha: no hace falta mandar nada.")
      load_form
      return render :show, status: :unprocessable_entity
    end

    if @submission.save
      kept = replace_earlier(@submission)
      load_form
      following = next_missing(@submission.participant_id)
      notice = if kept
        "Recibido: #{@submission.name}. Otra persona también lo mandó hace poco: el equipo revisa los dos."
      elsif following
        still = helpers.bishop_missing_parts(@submission.participant_id).to_sentence
        [ "Recibido: #{@submission.name}.", ("Todavía falta su #{still}." if still.present?),
          ("Sigue #{following.full_name}, ya está elegido." if following.id != @submission.participant_id) ].compact.join(" ")
      elsif @jovenes.any?
        "Recibido: #{@submission.name}. ¡Ya mandaste a todos los jóvenes de la lista!#{attendance_reminder}"
      else
        "Recibido: #{@submission.name}."
      end
      redirect_to bishop_form_path(@link.token, joven: following&.id), notice: notice
    else
      load_form
      photos = %i[document_photo portrait registration_form authorization].any? { |field| params.dig(:submission, field).present? }
      flash.now[:alert] = "Revisa lo marcado en rojo#{" y vuelve a elegir las fotos" if photos} antes de enviar."
      render :show, status: :unprocessable_entity
    end
  end

  private
    def set_link
      @link = BishopLink.find_active(params[:token])
      render :inactive, status: :not_found unless @link
    end

    def replace_earlier(submission)
      return false unless submission.participant_id

      # Solo se reemplaza lo que el nuevo envío trae: si antes mandó el documento y ahora los permisos, quedan los dos.
      new_parts = submission.parts
      earlier = DocumentSubmission.pending.where(participant_id: submission.participant_id).where.not(id: submission.id)
                                  .with_attached_portrait.with_attached_registration_form.with_attached_authorization
                                  .select { |other| (other.parts - new_parts).empty? }
      kept = params[:reemplazar] == "1" ? [] : earlier.select { |other| other.created_at >= seen_at }
      replaced_ids = (earlier - kept).map(&:id)
      DocumentSubmission.where(id: replaced_ids)
                        .update_all(status: DocumentSubmission.statuses[:discarded], reviewed_at: Time.current,
                                    reviewed_by_name: DocumentSubmission::REPLACED_BY, updated_at: Time.current)
      kept.any?
    end

    def attendance_reminder
      unanswered = @attendances.values.count(nil)
      " Falta confirmar la asistencia de #{unanswered}." if unanswered.positive?
    end

    def seen_at
      value = Float(params[:visto_en], exception: false)
      value ? Time.zone.at(value).clamp(1.day.ago, Time.current) : Time.current
    end

    def others_since(joven_id, since)
      @link.submissions.where(participant_id: joven_id, created_at: since..).where.not(status: :discarded).order(:created_at).last
    end

    def progress_version
      sent = @link.submissions.pick(Arel.sql("count(*)"), Arel.sql("max(updated_at)"))
      attendance = @link.jovenes.reorder(nil).pick(Arel.sql("count(*)"), Arel.sql("count(event_attendance)"), Arel.sql("max(event_attendance_at)"))
      [ sent[0], sent[1]&.to_f, attendance[0], attendance[1], attendance[2]&.to_f, @link.requests, @link.asks_permits ].join("-")
    end

    def progress_locals
      { jovenes: @jovenes, missing: @missing, attendances: @attendances, typed_count: @typed_count, version: progress_version,
        only_attendance: @link.asks_solo_asistencia? }
    end

    def joven_status(joven)
      states = @parts[joven.id].values
      if joven.event_attendance_no_asistira? then :no_asistira
      elsif states.include?(:reenviar) then :reenviar
      elsif states.include?(:falta) then :falta
      elsif states.include?(:revision) then :revision
      elsif @attendances[joven.id].nil? then :asistencia
      elsif @link.asks_solo_asistencia? then :asistira
      else @link.nothing_needed_for?(joven) ? :completo : :listo
      end
    end

    def next_missing(sent_id)
      others = @missing.reject { |joven| joven.id == sent_id }
      others.find { |joven| @parts[joven.id].values.exclude?(:revision) } || others.first || @missing.first
    end

    def load_form
      @seen_at = seen_at
      @progress_version = progress_version
      # identity_document solo decide qué pedir: el número nunca se pinta en la página pública.
      jovenes = @link.jovenes.select(:id, :first_name, :last_name, :identity_document, :event_attendance)
      jovenes = jovenes.with_attached_signed_registration_form.with_attached_signed_authorization if @link.asks_permits?
      @jovenes = jovenes.to_a
      @parts = @link.joven_parts(@jovenes)
      @attendances = @jovenes.to_h { |joven| [ joven.id, joven.event_attendance ] }
      @statuses = @jovenes.to_h { |joven| [ joven.id, joven_status(joven) ] }
      @needs_document = @jovenes.to_h { |joven| [ joven.id, @link.document_needed_for?(joven) ] }
      @needs_nothing = @jovenes.to_h { |joven| [ joven.id, @link.nothing_needed_for?(joven) ] }
      @needs_permits = @jovenes.to_h { |joven| [ joven.id, @link.permits_needed_for(joven) ] }
      @missing = @jovenes.select { |joven| @statuses[joven.id].in?(%i[falta reenviar]) }
      @not_coming = @jovenes.select { |joven| @statuses[joven.id] == :no_asistira }
      @sent = @jovenes - @missing - @not_coming
      @typed_count = @link.typed_submissions_count
    end

    def document_needed?(participant_id)
      participant_id ? @needs_document.fetch(participant_id, @link.asks_document?) : @link.asks_document?
    end

    def identity_left_blank?
      %i[document_number document_photo portrait].none? { |field| params.dig(:submission, field).present? }
    end

    def submission_params
      params.require(:submission).permit(:document_type, :document_number, :typed_name, :typed_birth_date, :document_photo, :portrait,
                                         :registration_form, :authorization)
    end
end
