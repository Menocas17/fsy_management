class RoomMapsController < ApplicationController
  before_action :require_rooms_viewer!
  before_action :require_rooms_manager!, only: :toggle_use
  helper_method :plan_only?

  SEARCH_LIMIT = 8

  def show
    @map = HotelMap.current
    @rooms = Room.includes(:hallway).to_a
    occupants = plan_only? ? {} : Participant.where(room: @rooms.map(&:number)).includes(:company).group_by(&:room)
    @tiles = helpers.room_tiles_from_occupants(@rooms, occupants, **hidden_holds).values.index_by { |tile| tile.room.number }
    @unmapped = @rooms.reject { |room| @map.include?(room.number) }.sort_by { |room| [ room.number.to_i, room.number ] }
    @focus = params[:cuarto].to_s.strip.presence
    @focus = nil unless @focus && (@map.include?(@focus) || @map.block(@focus))
    @person = Participant.find_by(id: params[:persona]) if @focus && params[:persona].present? && !plan_only?
    load_detail(@focus) if @focus
  end

  def room
    return redirect_to(room_map_path(cuarto: params[:id], persona: params[:persona])) unless turbo_frame_request?

    load_detail(params[:id])
    @person = Participant.find_by(id: params[:persona]) if params[:persona].present? && !plan_only?
    render partial: "room_maps/detail_frame"
  end

  def toggle_use
    room = Room.find_by!(number: params[:id])
    return redirect_to(room_map_path(cuarto: room.number), alert: "Este cuarto está apartado: cámbialo en Configurar hotel.") unless room.purpose_auto? || room.purpose_fuera_de_uso?

    room.update!(purpose: room.purpose_fuera_de_uso? ? :auto : :fuera_de_uso)
    state = room.purpose_fuera_de_uso? ? "fuera de uso" : "de nuevo en uso"
    record_audit!(category: :cuartos, action: "updated", target: room.hallway, summary: "Dejó el cuarto #{room.number} #{state}")
    redirect_to room_map_path(cuarto: room.number), status: :see_other, notice: "Cuarto #{room.number} #{state}."
  end

  def search
    @query = params[:q].to_s.strip.first(60)
    if @query.length >= 2 || @query.match?(/\A\d+\z/)
      @people_locked = plan_only? && @query.match?(/[[:alpha:]]/)
      @people = plan_only? ? [] : Participant.search_full_name(@query).where.not(room: [ nil, "" ]).includes(:company)
                           .order(:first_name, :last_name).limit(SEARCH_LIMIT).to_a
      @rooms = @query.match?(/\d/) ? Room.includes(:hallway).where("number LIKE ?", "%#{Room.sanitize_sql_like(@query)}%").order(:number).limit(SEARCH_LIMIT).to_a : []
    end
    render partial: "room_maps/results"
  end

  private
    def plan_only?
      jovenes_hidden_here? && Current.user.room_occupants_hidden?
    end

    def hidden_holds = plan_only? ? { holds: {} } : {}

    def load_detail(number)
      @map ||= HotelMap.current
      @detail_number = number.to_s
      @detail_room = Room.includes(:hallway).find_by(number: @detail_number)
      @detail_block = @map.block(@detail_number) unless @detail_room
      return unless @detail_room

      @detail_occupants = plan_only? ? [] : @detail_room.occupants.includes(:company).with_attached_avatar.order(:rol, :first_name, :last_name).to_a
      @detail_tile = helpers.room_tiles_from_occupants([ @detail_room ], { @detail_room.number => @detail_occupants }, **hidden_holds)[@detail_room.id]
      @hold_staff = BedHold.candidates.to_a if can_manage_bed_holds? && @detail_tile.named.any? && !@detail_room.purpose_fuera_de_uso?
    end
end
