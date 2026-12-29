class RoomChangesController < ApplicationController
  before_action :require_rooms_manager!
  before_action :set_person

  def show
    return redirect_to(rooms_path) unless turbo_frame_request?

    load_options
  end

  def create
    partner = Participant.find_by(id: params[:con]) if params[:con].present?
    return render_options("Esa persona ya no está: elige otra.") if params[:con].present? && partner.nil?

    result = RoomChange.apply(person: @person, number: params[:cuarto].to_s, from: params[:desde], partner: partner,
                              permission: (params[:huella] if params[:permiso] == "1"), special_rules: Current.user.superadmin?)
    @change = result.change
    case result.status
    when :done then finish
    when :needs_permission then render_in_dialog("review")
    when :held then render_options("El cuarto #{@change.held_room.number} es de «Matrimonio área»: no se toca.")
    when :full then render_options("El cuarto #{@change.to} se acaba de llenar: elige con quién intercambiar.", query: @change.to)
    else render_options("Los cuartos cambiaron mientras elegías: revisa de nuevo.")
    end
  end

  private
    def set_person
      @person = Participant.coming.find(params[:participant_id])
    end

    def load_options(query = params[:q])
      @options = RoomChangeOptions.new(person: @person, query: query)
      @current_room = Room.includes(:hallway).find_by(number: @person.room) if @person.room.present?
    end

    def render_options(message, query: params[:q])
      @message = message
      @person.reload
      load_options(query)
      render_in_dialog("panel")
    end

    # Un 422 en HTML se queda en el marco de los resultados, donde está el botón; el stream llega al del diálogo.
    def render_in_dialog(partial)
      render turbo_stream: turbo_stream.update("room_change", partial: "room_changes/#{partial}", formats: :html), status: :unprocessable_entity
    end

    def finish
      record_audit!(category: :cuartos, action: "updated", target: @person, summary: @change.summary)
      notice = if @change.swap?
        "#{@person.full_name} pasó al cuarto #{@change.to} y #{@change.partner.full_name} #{@change.from ? "al #{@change.from}" : "quedó sin cuarto"}."
      else
        "#{@person.full_name} pasó al cuarto #{@change.to}."
      end
      respond_to do |format|
        format.turbo_stream do
          flash[:notice] = notice
          # Sin vaciarlo, el refresco reusa el aviso anterior, que se borra con su propio reloj.
          render turbo_stream: [ turbo_stream.update("flash-messages", ""), turbo_stream.refresh(request_id: nil) ]
        end
        format.html { redirect_to rooms_path, notice: notice, status: :see_other }
      end
    end
end
