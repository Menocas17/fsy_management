class Hotel::MapsController < Hotel::BaseController
  SEARCH_LIMIT = 8

  def show
    @map = HotelMap.current
    @occupancy = HotelOccupancy.new(Room.includes(:hallway).to_a)
    @focus = params[:cuarto].to_s.strip.presence
    @focus = nil unless @focus && @map.room(@focus)
    @number = @focus
  end

  def room
    return redirect_to(hotel_map_path(cuarto: params[:id])) unless turbo_frame_request?

    @number = params[:id].to_s
    @occupancy = HotelOccupancy.new(Room.includes(:hallway).where(number: @number).to_a)
    render partial: "hotel/maps/detail_frame"
  end

  def search
    @query = params[:q].to_s.strip.first(Room::NUMBER_MAX)
    @rooms = @query.match?(/\d/) ? Room.includes(:hallway).where("number LIKE ?", "%#{Room.sanitize_sql_like(@query)}%").order(:number).limit(SEARCH_LIMIT) : []
    render partial: "hotel/maps/results"
  end
end
