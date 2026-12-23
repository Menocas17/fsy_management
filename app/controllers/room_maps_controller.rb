# El mapa del hotel (HotelMap): el plano con cada cuarto pintado por género, como en el tablero de pasillos (rosa
# mujeres, azul hombres, índigo los de adultos). Tocar un cuarto abre su detalle (room), que llega a un turbo-frame; ?cuarto= abre
# el mapa con ese cuarto marcado (así llega la ficha de una persona, con ?persona=), y la búsqueda encuentra el
# cuarto de alguien. Lo ve el mismo staff que el tablero.
# Con los jóvenes cerrados (CompanyReveal) el mapa sigue abierto, pero solo como plano (plan_only?): los cuartos sin
# pintar, el detalle avisa que todavía no hay acceso a quién duerme ahí y buscar un nombre también. Así el consejero conoce el hotel sin
# saber dónde están los jóvenes.
class RoomMapsController < ApplicationController
  before_action :require_rooms_viewer!
  helper_method :plan_only?

  SEARCH_LIMIT = 8

  def show
    @map = HotelMap.current
    @rooms = Room.includes(:hallway).to_a
    occupants = plan_only? ? {} : Participant.where(room: @rooms.map(&:number)).includes(:company).group_by(&:room)
    @tiles = helpers.room_tiles_from_occupants(@rooms, occupants).values.index_by { |tile| tile.room.number }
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

  def search
    @query = params[:q].to_s.strip.first(60)
    if @query.length >= 2 || @query.match?(/\A\d+\z/)
      # Con los jóvenes cerrados, buscar un nombre avisa que todavía no hay acceso (los números sí se buscan).
      @people_locked = plan_only? && @query.match?(/[[:alpha:]]/)
      @people = plan_only? ? [] : Participant.search_full_name(@query).where.not(room: [ nil, "" ]).includes(:company)
                           .order(:first_name, :last_name).limit(SEARCH_LIMIT).to_a
      @rooms = @query.match?(/\d/) ? Room.includes(:hallway).where("number LIKE ?", "%#{Room.sanitize_sql_like(@query)}%").order(:number).limit(SEARCH_LIMIT).to_a : []
    end
    render partial: "room_maps/results"
  end

  private
    def plan_only?
      jovenes_hidden_here?
    end

    # Lo que muestra el panel de un cuarto o bloque del plano: el cuarto configurado con quién duerme ahí, o lo
    # que se sabe de un cuarto del plano que no se usa y de un bloque sin número.
    def load_detail(number)
      @map ||= HotelMap.current
      @detail_number = number.to_s
      @detail_room = Room.includes(:hallway).find_by(number: @detail_number)
      @detail_block = @map.block(@detail_number) unless @detail_room
      return unless @detail_room

      @detail_occupants = plan_only? ? [] : @detail_room.occupants.includes(:company).with_attached_avatar.order(:rol, :first_name, :last_name).to_a
      @detail_tile = helpers.room_tiles_from_occupants([ @detail_room ], { @detail_room.number => @detail_occupants })[@detail_room.id]
    end
end
