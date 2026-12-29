class ReservesController < ApplicationController
  before_action :require_reserve_manager!
  before_action :set_reserved, only: %i[restore destroy]

  def index
    scope = Participant.in_reserve
    scope = scope.search_full_name(params[:query]) if params[:query].present?
    scope = scope.by_stake(params[:stake]).by_ward(params[:ward]).by_gender(params[:gender]).by_role(params[:rol])
    @pagy, @participants = pagy(scope.includes(:user, :left_company).order(reserved_at: :desc, id: :desc))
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
                notice: restored_notice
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
    def restored_notice
      name = @participant.full_name
      return "#{name} volvió a la app, y sigue marcado como que no asistirá." if @participant.not_coming?

      missing = helpers.missing_places(@participant)
      "#{name} volvió a la app#{missing.any? ? ". Falta asignarle #{missing.join(" y ")}." : " con su compañía y su cuarto."}"
    end

    def set_reserved
      @participant = Participant.in_reserve.find(params[:id])
    end

    def require_reserve_manager!
      redirect_to dashboard_path, alert: "Acceso no autorizado" unless can_manage_reserve?
    end
end
