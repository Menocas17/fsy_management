class RoomChangeOptions
  LIMIT = 8

  RoomOption = Data.define(:room, :occupants) do
    def held? = room.purpose_matrimonio_area?
    def free = held? ? 0 : [ room.capacity - occupants.size - room.held_beds, 0 ].max
    def full? = free.zero?
  end
  PersonOption = Data.define(:person, :option)

  def initialize(person:, query: nil)
    @person = person
    @query = query.to_s.strip.first(60)
  end

  attr_reader :query

  def searching? = @query.length >= 2 || @query.match?(/\A\d+\z/)

  def rooms
    return [] unless @query.match?(/\d/)

    @rooms ||= options(Room.where("number LIKE ?", "%#{Room.sanitize_sql_like(@query)}%").where.not(number: @person.room.to_s)
                           .order(Arel.sql("char_length(number)"), :number).limit(LIMIT))
  end

  def people
    return [] unless searching? && @query.match?(/[[:alpha:]]/)

    @people ||= begin
      found = Participant.search_full_name(@query).where(room: Room.select(:number)).where.not(id: @person.id).where.not(room: @person.room.to_s)
                         .includes(:company).order(:first_name, :last_name).limit(LIMIT).to_a
      by_room = options(Room.where(number: found.map(&:room))).index_by { |option| option.room.number }
      found.map { |person| PersonOption.new(person, by_room.fetch(person.room)) }
    end
  end

  def suggestions
    @suggestions ||= begin
      sleeping = Participant.where.not(room: [ nil, "" ]).where.not(id: @person.id).pluck(:room, :gender, :rol, :company_id).group_by(&:first)
      current = Room.find_by(number: @person.room) if @person.room.present?
      fits = Room.includes(:hallway, :bed_holds).where(purpose: :auto).where.not(number: @person.room.to_s).select do |room|
        room.bed_for?(@person, sleeping.fetch(room.number, []).map { |_, gender, rol, _| [ gender, rol ] })
      end
      best = fits.min_by(LIMIT) do |room|
        mates = sleeping.fetch(room.number, []).count { |row| @person.company_id && row.last == @person.company_id }
        same_hallway = current&.hallway_id == room.hallway_id
        [ -mates, same_hallway ? 0 : 1, same_hallway ? (room.position - current.position).abs : 0, room.hallway.position, room.position ]
      end
      options(Room.where(id: best.map(&:id))).sort_by { |option| best.index(option.room) }
    end
  end

  private
    def options(scope)
      list = scope.includes(:hallway, :bed_holds).to_a
      occupants = Participant.where(room: list.map(&:number)).includes(:company, Participant::AVATAR_PRELOAD)
                             .order(:rol, :first_name, :last_name).group_by(&:room)
      list.map { |room| RoomOption.new(room, occupants.fetch(room.number, [])) }
    end
end
