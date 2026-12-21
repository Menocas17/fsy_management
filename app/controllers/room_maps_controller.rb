# El mapa del hotel (HotelMap): el plano con cada cuarto pintado como en el tablero de pasillos (rosa mujeres,
# azul hombres) o por compañía. Tocar un cuarto abre su detalle (room), que llega a un turbo-frame; ?cuarto= abre
# el mapa con ese cuarto marcado (así llega la ficha de una persona, con ?persona=), y la búsqueda encuentra el
# cuarto de alguien. Lo ve el mismo staff que el tablero.
class RoomMapsController < ApplicationController
  before_action :require_rooms_viewer!

  SEARCH_LIMIT = 8
  # Cómo se ve el fondo: el plano dibujado (script/hotel_map_layers.rb) o la imagen del PDF ampliada, con los
  # cuartos encima sin pintar, solo para tocarlos. ?plano=foto elige la imagen.
  BACKGROUNDS = %w[dibujo foto].freeze

  def show
    @map = HotelMap.current
    @background = BACKGROUNDS.include?(params[:plano]) ? params[:plano] : BACKGROUNDS.first
    @rooms = Room.includes(:hallway).to_a
    occupants = Participant.where(room: @rooms.map(&:number)).includes(:company).group_by(&:room)
    @tiles = helpers.room_tiles_from_occupants(@rooms, occupants).values.index_by { |tile| tile.room.number }
    @unmapped = @rooms.reject { |room| @map.include?(room.number) }.sort_by { |room| [ room.number.to_i, room.number ] }
    @wings = wings
    @focus = params[:cuarto].to_s.strip.presence
    @focus = nil unless @focus && (@map.include?(@focus) || @map.block(@focus))
    @person = Participant.find_by(id: params[:persona]) if @focus && params[:persona].present?
    load_detail(@focus) if @focus
  end

  def room
    return redirect_to(room_map_path(cuarto: params[:id], persona: params[:persona])) unless turbo_frame_request?

    load_detail(params[:id])
    @person = Participant.find_by(id: params[:persona]) if params[:persona].present?
    render partial: "room_maps/detail_frame"
  end

  def search
    @query = params[:q].to_s.strip.first(60)
    if @query.length >= 2 || @query.match?(/\A\d+\z/)
      @people = Participant.search_full_name(@query).where.not(room: [ nil, "" ]).includes(:company)
                           .order(:first_name, :last_name).limit(SEARCH_LIMIT).to_a
      @rooms = @query.match?(/\d/) ? Room.includes(:hallway).where("number LIKE ?", "%#{Room.sanitize_sql_like(@query)}%").order(:number).limit(SEARCH_LIMIT).to_a : []
    end
    render partial: "room_maps/results"
  end

  private
    # La ocupación por ala (la letra del pasillo: A, B, C, D) para el resumen: camas que se usan, cuántos duermen
    # y de qué género son, contando solo los cuartos del plano que no están fuera de uso.
    def wings
      @rooms.select { |room| @map.include?(room.number) && !room.purpose_fuera_de_uso? }
            .group_by { |room| room.hallway.name.first }.sort.map do |letter, rooms|
        tiles = rooms.map { |room| @tiles[room.number] }
        genders = tiles.select { |tile| tile.count.positive? && tile.kind == :jovenes }.map(&:gender).compact.uniq
        { letter: letter, beds: rooms.sum(&:capacity), sleeping: tiles.sum(&:count), gender: genders.one? ? genders.first : nil }
      end
    end

    # Lo que muestra el panel de un cuarto o bloque del plano: el cuarto configurado con quién duerme ahí, o lo
    # que se sabe de un cuarto del plano que no se usa y de un bloque sin número.
    def load_detail(number)
      @map ||= HotelMap.current
      @detail_number = number.to_s
      @detail_room = Room.includes(:hallway).find_by(number: @detail_number)
      @detail_block = @map.block(@detail_number) unless @detail_room
      return unless @detail_room

      @detail_occupants = @detail_room.occupants.includes(:company).with_attached_avatar.order(:rol, :first_name, :last_name).to_a
      @detail_tile = helpers.room_tiles_from_occupants([ @detail_room ], { @detail_room.number => @detail_occupants })[@detail_room.id]
    end
end
