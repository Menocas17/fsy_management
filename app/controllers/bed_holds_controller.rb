class BedHoldsController < ApplicationController
  before_action :require_bed_holds_manager!
  before_action :set_hold, only: %i[destroy assign]

  def create
    room = Room.find_by!(number: params[:cuarto])
    hold = nil
    free = room.with_lock do
      free = room.purpose_matrimonio_area? || room.occupants.count + room.bed_holds.count < room.capacity
      hold = room.bed_holds.create(params.expect(bed_hold: %i[name note gender])) if free
      free
    end
    return redirect_to(room_path(room), alert: "El cuarto #{room.number} ya no tiene camas libres.") unless free
    return redirect_to(room_path(room), alert: "Escribe el nombre de quien va a dormir ahí.") unless hold.persisted?

    record_audit!(category: :cuartos, action: "created", target: room.hallway, summary: "Apartó una cama del cuarto #{room.number} para #{hold.label}")
    redirect_to room_path(room), status: :see_other, notice: "Cama apartada para #{hold.name}."
  end

  def assign
    back = helpers.safe_return_to(room_path(@room))
    person = BedHold.candidates.find_by(id: params[:participant_id])
    return redirect_to(back, alert: "Elige a alguien del staff.") unless person

    from = person.room.presence
    @hold.give_to!(person)
    record_audit!(category: :cuartos, action: "updated", target: person,
                  summary: "Le dio a #{person.full_name} la cama apartada para #{@hold.name} en el cuarto #{@room.number}#{" (estaba en el #{from})" if from && from != @room.number}")
    redirect_to back, status: :see_other, notice: "#{person.full_name} ya está en el cuarto #{@room.number}."
  end

  def destroy
    @hold.destroy!
    record_audit!(category: :cuartos, action: "destroyed", target: @room.hallway, summary: "Quitó a #{@hold.label} de las camas apartadas del cuarto #{@room.number}")
    redirect_to room_path(@room), status: :see_other, notice: "Se quitó a #{@hold.name} del cuarto #{@room.number}."
  end

  private
    def require_bed_holds_manager!
      raise ActionController::RoutingError, "Not Found" unless can_manage_bed_holds?
    end

    def set_hold
      @hold = BedHold.includes(room: :hallway).find(params[:id])
      @room = @hold.room
    end
end
