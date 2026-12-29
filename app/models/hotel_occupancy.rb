class HotelOccupancy
  STATE_LABELS = { "staff" => "Ocupado", "empty" => "Libre", "off" => "Fuera de uso", "unused" => "No se usa" }.freeze

  attr_reader :rooms

  def initialize(rooms)
    @rooms = rooms.index_by(&:number)
    @people = Participant.where(room: @rooms.keys).group(:room).count
    @held = BedHold.where(room_id: rooms.map(&:id)).group(:room_id).count
  end

  def room(number) = rooms[number.to_s]

  def taken(number)
    room = room(number)
    return 0 unless room

    people = @people.fetch(room.number, 0)
    room.purpose_matrimonio_area? ? [ people, room.capacity ].max : people + @held.fetch(room.id, 0)
  end

  def state(number)
    room = room(number)
    return "unused" unless room
    return "staff" if taken(number).positive?

    room.purpose_fuera_de_uso? ? "off" : "empty"
  end

  def title(number)
    room = room(number)
    parts = [ "Cuarto #{number}", STATE_LABELS.fetch(state(number)) ]
    parts << "#{taken(number)} de #{room.capacity} camas ocupadas" if room && state(number) != "off"
    parts.join(" · ")
  end
end
