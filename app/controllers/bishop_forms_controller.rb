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
  rate_limit to: 400, within: 10.minutes, only: %i[progress status], name: "poll",
             with: -> { head :too_many_requests }

  def progress
    version = progress_version
    return head :no_content if params[:v].to_s == version

    load_form
    response.set_header("X-Progress-Version", version)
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
    @resending = @statuses[@submission.participant_id] if @submission.participant_id && @statuses[@submission.participant_id].in?(%i[revision listo])
    @submission.includes_document = document_needed?(@submission.participant_id)
  end

  def create
    @submission = @link.submissions.new(submission_params)
    @submission.participant = @link.jovenes.find_by(id: params.dig(:submission, :participant_id)) if params.dig(:submission, :participant_id).present?
    @submission.typed_name = @submission.typed_birth_date = nil if @submission.participant
    # Lo que se pide lo decide el servidor, no lo que llegue en el formulario.
    @submission.includes_document = @link.document_needed_for?(@submission.participant)
    @submission.portrait = nil unless @link.asks_portrait?
    if @submission.participant && @link.nothing_needed_for?(@submission.participant)
      @submission.errors.add(:base, "#{@submission.participant.full_name} ya tiene su documento en la ficha: no hace falta mandarlo.")
      load_form
      return render :show, status: :unprocessable_entity
    end

    if @submission.save
      kept = replace_earlier(@submission)
      load_form
      following = @missing.first
      notice = if kept
        "Recibido: #{@submission.name}. Otra persona también lo mandó hace poco: el equipo revisa los dos."
      elsif following
        "Recibido: #{@submission.name}. Sigue #{following.full_name}, ya está elegido."
      elsif @jovenes.any?
        "Recibido: #{@submission.name}. ¡Ya mandaste a todos los jóvenes de la lista!"
      else
        "Recibido: #{@submission.name}."
      end
      redirect_to bishop_form_path(@link.token, joven: following&.id), notice: notice
    else
      load_form
      photos = params.dig(:submission, :document_photo).present? || params.dig(:submission, :portrait).present?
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

      earlier = DocumentSubmission.pending.where(participant_id: submission.participant_id).where.not(id: submission.id)
      kept = params[:reemplazar] == "1" ? earlier.none : earlier.where(created_at: seen_at..)
      kept_any = kept.exists?
      earlier.where.not(id: kept.select(:id))
                        .update_all(status: DocumentSubmission.statuses[:discarded], reviewed_at: Time.current,
                                    reviewed_by_name: DocumentSubmission::REPLACED_BY, updated_at: Time.current)
      kept_any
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
      [ sent[0], sent[1]&.to_f, @link.jovenes.count, @link.requests ].join("-")
    end

    def progress_locals
      { jovenes: @jovenes, missing: @missing, sent: @sent, statuses: @statuses, typed_count: @typed_count, token: @link.token,
        version: progress_version }
    end

    def load_form
      @seen_at = seen_at
      @progress_version = progress_version
      # identity_document solo decide qué pedir: el número nunca se pinta en la página pública.
      @jovenes = @link.jovenes.select(:id, :first_name, :last_name, :identity_document).to_a
      statuses = @link.joven_statuses
      @statuses = @jovenes.to_h do |joven|
        [ joven.id, @link.nothing_needed_for?(joven) ? statuses.fetch(joven.id, :completo) : statuses.fetch(joven.id, :falta) ]
      end
      @needs_document = @jovenes.to_h { |joven| [ joven.id, @link.document_needed_for?(joven) ] }
      @missing = @jovenes.select { |joven| @statuses[joven.id].in?(%i[falta reenviar]) }
      @sent = @jovenes - @missing
      @typed_count = @link.typed_submissions_count
    end

    def document_needed?(participant_id)
      participant_id ? @needs_document.fetch(participant_id, @link.asks_document?) : @link.asks_document?
    end

    def submission_params
      params.require(:submission).permit(:document_type, :document_number, :typed_name, :typed_birth_date, :document_photo, :portrait)
    end
end
