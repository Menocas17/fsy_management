class DocumentSubmissionsController < ApplicationController
  include ActiveStorage::SetCurrent
  include StakeWardFilter

  before_action :require_bishop_forms_manager!
  before_action :set_submission, only: %i[approve discard photo]

  TABS = { "por-revisar" => :pending, "aprobados" => :approved, "descartados" => :discarded }.freeze

  def index
    @tab = TABS.key?(params[:vista]) ? params[:vista] : "por-revisar"
    filtered = DocumentSubmission.all
    filtered = filtered.joins(:bishop_link).where(bishop_links: stake_ward_params) if filter_stake
    @counts = filtered.group(:status).count
    scope = filtered.where(status: TABS.fetch(@tab))
                              .includes(:bishop_link, :participant, document_photo_attachment: :blob, portrait_attachment: :blob)
    scope = @tab == "por-revisar" ? scope.order(:created_at, :id) : scope.order(reviewed_at: :desc, id: :desc)
    @pagy, @submissions = pagy(scope, limit: 20)
    if @tab == "por-revisar" && @submissions.any? { |submission| submission.participant_id.nil? }
      @all_jovenes = Participant.jovenes.order(:first_name, :last_name).select(:id, :first_name, :last_name, :stake, :ward).to_a
    end
    @links_count = BishopLink.count
  end

  def approve
    return redirect_to(document_submissions_path, alert: "Ese envío ya se revisó.") unless @submission.pending?

    @submission.assign_attributes(review_params)
    if params.dig(:submission, :participant_id).present?
      @submission.participant = Participant.jovenes.find_by(id: params.dig(:submission, :participant_id))
    end

    unless @submission.save
      return redirect_to document_submissions_path(anchor: anchor), alert: @submission.errors.full_messages.to_sentence
    end

    use_portrait = !@submission.includes_document? || params[:use_portrait] == "1"
    if @submission.approve!(by_name: actor_name, use_portrait: use_portrait)
      name = @submission.participant.full_name
      if @submission.includes_document?
        record_audit!(category: :participantes, action: "updated", target: @submission.participant,
                      summary: "Aprobó el #{@submission.document_type_label.downcase} que mandó #{@submission.bishop_link.ward_label} para #{name}" \
                               "#{" y su foto" if use_portrait && @submission.portrait.attached?}")
        redirect_to document_submissions_path, notice: "Listo: #{name} ya tiene su documento en la ficha."
      else
        record_audit!(category: :participantes, action: "updated", target: @submission.participant,
                      summary: "Aprobó la foto que mandó #{@submission.bishop_link.ward_label} para #{name}")
        redirect_to document_submissions_path, notice: "Listo: #{name} ya tiene su foto en la ficha."
      end
    else
      redirect_to document_submissions_path(anchor: anchor), alert: @submission.errors.full_messages.to_sentence
    end
  end

  def discard
    return redirect_to(document_submissions_path, alert: "Ese envío ya se revisó.") unless @submission.pending?

    @submission.discard!(by_name: actor_name)
    record_audit!(category: :participantes, action: "deleted", target: nil,
                  summary: "Descartó el documento que mandó #{@submission.bishop_link.ward_label} para #{@submission.name}")
    redirect_to document_submissions_path, notice: "Envío descartado."
  end

  def photo
    attachment = params[:kind] == "retrato" ? @submission.portrait : @submission.document_photo
    raise ActiveRecord::RecordNotFound unless attachment.attached?

    redirect_to attachment.url(expires_in: 5.minutes, disposition: :inline), allow_other_host: true
  end

  private
    def set_submission
      @submission = DocumentSubmission.find(params[:id])
    end

    def review_params
      params.fetch(:submission, {}).permit(:document_type, :document_number)
    end

    def anchor
      "envio-#{@submission.id}"
    end

    def actor_name
      Current.real_user&.participant&.full_name || "Administrador del sistema"
    end
end
