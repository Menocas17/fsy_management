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

  def show
    @submission = DocumentSubmission.new(document_type: :cedula)
    load_form
  end

  def create
    @submission = @link.submissions.new(submission_params)
    @submission.participant = @link.jovenes.find_by(id: params.dig(:submission, :participant_id)) if params.dig(:submission, :participant_id).present?
    # Si eligió de la lista, lo escrito a mano no cuenta.
    @submission.typed_name = @submission.typed_birth_date = nil if @submission.participant

    if @submission.save
      redirect_to bishop_form_path(@link.token), notice: "Recibido: #{@submission.name}. Puedes mandar el siguiente."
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

    def load_form
      @jovenes = @link.jovenes.select(:id, :first_name, :last_name)
      @sent_ids = @link.submissions.where.not(status: :discarded).where.not(participant_id: nil).distinct.pluck(:participant_id).to_set
    end

    def submission_params
      params.require(:submission).permit(:document_type, :document_number, :typed_name, :typed_birth_date, :document_photo, :portrait)
    end
end
