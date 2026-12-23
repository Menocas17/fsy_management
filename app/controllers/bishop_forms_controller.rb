# El formulario público de los obispos (BishopLink): se abre sin iniciar sesión, con el token del enlace. Manda el
# número de identificación de un joven de su barrio, la foto del documento y, si la tiene, la foto del joven. Nada
# toca la ficha: queda «Por revisar» (DocumentSubmissionsController). La página no muestra nada de las fichas,
# solo los nombres de los jóvenes del barrio para elegir a quién corresponde cada envío.
class BishopFormsController < ApplicationController
  allow_unauthenticated_access
  allow_jovenes
  layout "auth"

  # El enlace se comparte: el tope va por enlace (un obispo manda decenas seguidas) y otro, más alto, por IP.
  rate_limit to: 60, within: 10.minutes, only: :create, name: "link",
             by: -> { Digest::SHA256.hexdigest(params[:token].to_s) },
             with: -> { redirect_to bishop_form_path(params[:token]), alert: "Son muchos envíos seguidos: espera unos minutos y sigue." }
  rate_limit to: 200, within: 10.minutes, only: :create, name: "ip",
             with: -> { redirect_to bishop_form_path(params[:token]), alert: "Son muchos envíos seguidos: espera unos minutos y sigue." }

  before_action :set_link

  # ?joven= deja elegido a ese joven (el botón «Enviar» de la lista, o el siguiente tras un envío).
  def show
    @submission = DocumentSubmission.new(document_type: :cedula)
    load_form
    @submission.participant_id = @jovenes.find { |joven| joven.id == params[:joven] }&.id
    # Volver a mandar a alguien ya enviado (una foto mejor, un número corregido): se avisa que reemplaza lo anterior.
    @resending = @statuses[@submission.participant_id] if @submission.participant_id && @statuses[@submission.participant_id].in?(%i[revision listo])
    @submission.includes_document = document_needed?(@submission.participant_id)
  end

  def create
    @submission = @link.submissions.new(submission_params)
    @submission.participant = @link.jovenes.find_by(id: params.dig(:submission, :participant_id)) if params.dig(:submission, :participant_id).present?
    # Si eligió de la lista, lo escrito a mano no cuenta.
    @submission.typed_name = @submission.typed_birth_date = nil if @submission.participant
    # Qué se pide lo decide el servidor (enlace + ficha), no lo que llegue: lo que no se pidió no se guarda.
    @submission.includes_document = @link.document_needed_for?(@submission.participant)
    @submission.portrait = nil unless @link.asks_portrait?
    if @submission.participant && @link.nothing_needed_for?(@submission.participant)
      @submission.errors.add(:base, "#{@submission.participant.full_name} ya tiene su documento en la ficha: no hace falta mandarlo.")
      load_form
      return render :show, status: :unprocessable_entity
    end

    if @submission.save
      replace_earlier(@submission)
      load_form
      following = @missing.first
      notice = if following
        "Recibido: #{@submission.name}. Sigue #{following.full_name}, ya está elegido."
      elsif @jovenes.any?
        "Recibido: #{@submission.name}. ¡Ya mandaste a todos los jóvenes de la lista!"
      else
        "Recibido: #{@submission.name}."
      end
      redirect_to bishop_form_path(@link.token, joven: following&.id), notice: notice
    else
      load_form
      # El navegador no guarda los archivos elegidos al volver a pintar el formulario: hay que elegirlos otra vez.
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

    # Los jóvenes del barrio con su estado: los que faltan (o hay que volver a mandar) van primero.
    # Lo nuevo reemplaza a lo que el obispo mandó antes para ese joven y nadie revisó todavía: el revisor solo ve
    # el más reciente. Lo ya aprobado se queda (está en la ficha): el nuevo se revisa y, al aprobarlo, lo reemplaza.
    def replace_earlier(submission)
      return unless submission.participant_id

      DocumentSubmission.pending.where(participant_id: submission.participant_id).where.not(id: submission.id)
                        .update_all(status: DocumentSubmission.statuses[:discarded], reviewed_at: Time.current,
                                    reviewed_by_name: DocumentSubmission::REPLACED_BY, updated_at: Time.current)
    end

    # identity_document solo para saber qué pedirle a cada uno: el número nunca llega a la página.
    def load_form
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

    # Lo que se pide al joven elegido (o, sin elegir, lo que pide el enlace). Para pintar el formulario de entrada.
    def document_needed?(participant_id)
      participant_id ? @needs_document.fetch(participant_id, @link.asks_document?) : @link.asks_document?
    end

    def submission_params
      params.require(:submission).permit(:document_type, :document_number, :typed_name, :typed_birth_date, :document_photo, :portrait)
    end
end
