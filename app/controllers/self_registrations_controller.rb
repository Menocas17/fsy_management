class SelfRegistrationsController < ApplicationController
  include ActiveStorage::SetCurrent
  include StakeWardFilter

  before_action :require_self_registrations_reviewer!
  before_action :set_registration, only: %i[show approve reject]

  TABS = { "por-revisar" => :pending, "aprobados" => :approved, "descartados" => :rejected }.freeze

  def index
    @tab = TABS.key?(params[:vista]) ? params[:vista] : "por-revisar"
    filtered = SelfRegistration.all
    filtered = filtered.where("answers->>'stake' = ?", filter_stake) if filter_stake
    filtered = filtered.where("answers->>'ward' = ?", filter_ward) if filter_ward
    @counts = filtered.group(:status).count
    scope = filtered.where(status: TABS.fetch(@tab)).includes(:participant, registration_link: :logistics_area, photo_attachment: :blob)
    scope = @tab == "por-revisar" ? scope.order(:created_at, :id) : scope.order(reviewed_at: :desc, id: :desc)
    @pagy, @registrations = pagy(scope, limit: 20)
    @links_count = RegistrationLink.count
  end

  def show
    @participant = @registration.to_participant
  end

  def approve
    return redirect_to(self_registrations_path, alert: "Ese registro ya se revisó.") unless @registration.pending?

    @participant = Participant.new(params.expect(participant: allowed_participant_attributes))
    @participant.avatar.attach(@registration.photo.blob) if @registration.photo.attached?
    saved = @registration.with_lock do
      next :reviewed unless @registration.pending?
      next false unless @participant.save

      @registration.update!(status: :approved, participant: @participant, reviewed_by_name: actor_name, reviewed_at: Time.current)
    end
    return redirect_to(self_registrations_path, alert: "Ese registro ya se revisó.") if saved == :reviewed

    if saved
      record_audit!(category: :participantes, action: "created", target: @participant,
                    summary: "Aprobó el autorregistro de #{@participant.full_name} y creó su ficha (#{Participant.role_label(@participant.rol)})")
      redirect_to participant_path(@participant), notice: "Ficha creada para #{@participant.full_name}."
    else
      flash.now[:alert] = @participant.errors.full_messages.first
      render :show, status: :unprocessable_entity
    end
  end

  def reject
    return redirect_to(self_registrations_path, alert: "Ese registro ya se revisó.") unless @registration.pending?

    @registration.update!(status: :rejected, rejection_reason: (params[:motivo_otro].presence || params[:motivo]).to_s.strip.first(200).presence,
                          reviewed_by_name: actor_name, reviewed_at: Time.current)
    record_audit!(category: :participantes, action: "voided", target: nil,
                  summary: "Descartó el autorregistro de #{@registration.full_name}#{": #{@registration.rejection_reason}" if @registration.rejection_reason}")
    redirect_to self_registrations_path, notice: "Descartado el registro de #{@registration.full_name}."
  end

  private
    def set_registration
      @registration = SelfRegistration.includes(registration_link: :logistics_area).find(params[:id])
    end

    def actor_name
      Current.real_user&.participant&.full_name || "Administrador del sistema"
    end
end
