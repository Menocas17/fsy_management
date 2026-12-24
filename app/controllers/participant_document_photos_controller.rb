class ParticipantDocumentPhotosController < ApplicationController
  include ActiveStorage::SetCurrent
  IMAGE_TYPES = DocumentSubmission::IMAGE_TYPES
  MAX_BYTES = DocumentSubmission::MAX_BYTES

  before_action :set_participant
  before_action -> { deny_unless(can_view_identity_photo?(@participant), dashboard_path, "No estás autorizado para ver ese documento") }, only: :show
  before_action -> { deny_unless(can_edit_identity_photo?(@participant), participant_path(@participant), "No estás autorizado para cambiar ese documento") },
                except: :show

  # Documento de un menor: solo por un enlace que vence, nunca por la URL pública de R2.
  def show
    photo = @participant.identity_document_photo
    raise ActiveRecord::RecordNotFound unless photo.attached?

    redirect_to photo.url(expires_in: 5.minutes, disposition: :inline), allow_other_host: true
  end

  def update
    file = params[:identity_document_photo]
    error = if !file.respond_to?(:content_type) then "Elige una foto del documento."
    elsif IMAGE_TYPES.exclude?(Marcel::MimeType.for(file, declared_type: file.content_type)) then "Tiene que ser una imagen (JPG, PNG o HEIC)."
    elsif file.size > MAX_BYTES then "Pesa demasiado: hasta #{MAX_BYTES / 1.megabyte} MB."
    end
    return redirect_to(participant_path(@participant, anchor: "foto-documento"), alert: error) if error

    replaced = @participant.identity_document_photo.attached?
    @participant.identity_document_photo.attach(file)
    record_audit!(category: :participantes, action: "updated", target: @participant,
                  summary: "#{replaced ? "Cambió" : "Subió"} la foto del documento de #{@participant.full_name}")
    redirect_to participant_path(@participant, anchor: "foto-documento"), notice: "Foto del documento guardada."
  end

  def destroy
    @participant.identity_document_photo.purge_later
    record_audit!(category: :participantes, action: "updated", target: @participant,
                  summary: "Quitó la foto del documento de #{@participant.full_name}")
    redirect_to participant_path(@participant, anchor: "foto-documento"), notice: "Foto del documento quitada."
  end

  private
    def set_participant
      @participant = Participant.find(params[:participant_id])
    end
end
