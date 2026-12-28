class HotelAssignmentsController < ApplicationController
  before_action :require_rooms_manager!

  def show
    @assignment = HotelAssignment.new
    redirect_to hallways_path, notice: "Los cuartos ya coinciden con la lista del hotel." if @assignment.changes.empty?
  end

  def create
    assignment = HotelAssignment.new
    off = assignment.off_changes.size
    beds = assignment.capacity_changes.size
    if assignment.apply!.positive?
      record_audit!(category: :cuartos, action: "updated", target: nil,
                    summary: "Aplicó la asignación del hotel (#{assignment.name}): #{helpers.pluralize(beds, "cuarto")} con otras camas y #{helpers.pluralize(off, "cuarto")} fuera de uso")
    end
    redirect_to hallways_path, status: :see_other, notice: "Hotel actualizado: #{assignment.rooms_after} cuartos en uso y #{assignment.beds_after} camas."
  end
end
