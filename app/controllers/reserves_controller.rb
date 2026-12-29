class ReservesController < ApplicationController
  before_action :require_reserve_manager!
  before_action :set_reserved, only: %i[restore destroy]

  def index
    @counts = Participant.in_reserve.group(:rol).count
    @role = params[:rol].presence_in(@counts.keys)
    @participants = Participant.in_reserve.includes(:user, Participant::AVATAR_PRELOAD).order(reserved_at: :desc, id: :desc)
    @participants = @participants.where(rol: @role) if @role
  end

  def create
    participant = Participant.find(params[:participant_id])
    unless can_reserve_participant?(participant)
      return redirect_to participant_path(participant), alert: "Ni tu propia ficha ni la del administrador pasan a la reserva."
    end
    if participant.infirmary_visits.ongoing.exists?
      return redirect_to participant_path(participant), alert: "#{participant.full_name} tiene una visita abierta en enfermería: ciérrala antes de pasarlo a la reserva."
    end

    left = [ participant.company, *participant.auxiliar_companies ].compact.map(&:name)
    participant.reserve!
    record_audit!(category: :participantes, action: "reserved", target: participant,
                  summary: "Pasó a #{participant.full_name} a la reserva#{" (dejó: #{left.to_sentence})" if left.any?}")
    redirect_to reserves_path, status: :see_other, notice: "#{participant.full_name} quedó en la reserva."
  end

  def restore
    if (occupant = @participant.leadership_occupant)
      return redirect_to reserves_path, status: :see_other,
                                        alert: "#{occupant.full_name} ya ocupa ese lugar como #{@participant.role_label.downcase}: solo hay uno por género."
    end

    @participant.restore_from_reserve!
    record_audit!(category: :participantes, action: "restored", target: @participant,
                  summary: "Devolvió a #{@participant.full_name} de la reserva")
    redirect_to participant_path(@participant), status: :see_other,
                notice: "#{@participant.full_name} volvió a la app. Falta asignarle #{helpers.reserve_places(@participant).join(" y ")}."
  end

  def destroy
    unless @participant.destroy
      return redirect_to reserves_path, alert: "No se pudo borrar: #{@participant.errors.full_messages.to_sentence.presence || "inténtalo de nuevo"}."
    end

    record_audit!(category: :participantes, action: "destroyed", target: @participant,
                  summary: "Borró definitivamente de la reserva a #{@participant.full_name}")
    redirect_to reserves_path, status: :see_other, notice: "#{@participant.full_name} fue borrado definitivamente."
  end

  private
    def set_reserved
      @participant = Participant.in_reserve.find(params[:id])
    end

    def require_reserve_manager!
      redirect_to dashboard_path, alert: "Acceso no autorizado" unless can_manage_reserve?
    end
end
