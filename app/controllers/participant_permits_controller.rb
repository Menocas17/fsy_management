class ParticipantPermitsController < ApplicationController
  include ActiveStorage::SetCurrent

  before_action :set_participant_and_kind
  before_action -> { deny_unless(can_view_identity_photo?(@participant), dashboard_path, "No estás autorizado para ver ese permiso") }, only: :show
  before_action -> { deny_unless(can_edit_identity_photo?(@participant), participant_path(@participant), "No estás autorizado para cambiar ese permiso") },
                except: :show

  # Permiso de un menor: solo por un enlace que vence, nunca por la URL pública de R2.
  def show
    raise ActiveRecord::RecordNotFound unless @attachment.attached?

    redirect_to @attachment.url(expires_in: 5.minutes, disposition: :inline), allow_other_host: true
  end

  def update
    file = params[:file]
    error = if !file.respond_to?(:content_type) then "Elige una foto o un PDF."
    elsif (problem = SignedPermits.file_error(file, Marcel::MimeType.for(file, declared_type: file.content_type)))
      "#{problem.upcase_first}."
    end
    return redirect_to(participant_path(@participant, anchor: "permisos"), alert: error) if error

    replaced = @attachment.attached?
    @attachment.attach(file)
    record_audit!(category: :participantes, action: "updated", target: @participant,
                  summary: "#{replaced ? "Cambió" : "Subió"} #{@label.downcase} firmado de #{@participant.full_name}".sub("autorización firmado", "autorización firmada"))
    redirect_to participant_path(@participant, anchor: "permisos"), notice: "#{@label} guardado.".sub("Autorización guardado", "Autorización guardada")
  end

  def destroy
    @attachment.purge_later
    record_audit!(category: :participantes, action: "updated", target: @participant,
                  summary: "Quitó #{@label.downcase} firmado de #{@participant.full_name}".sub("autorización firmado", "autorización firmada"))
    redirect_to participant_path(@participant, anchor: "permisos"), notice: "#{@label} quitado.".sub("Autorización quitado", "Autorización quitada")
  end

  private
    def set_participant_and_kind
      @participant = Participant.jovenes.find(params[:participant_id])
      kind = SignedPermits.kind_for_slug(params[:kind])
      @label = SignedPermits.label(kind)
      @attachment = kind == "registration_form" ? @participant.signed_registration_form : @participant.signed_authorization
    end
end
