class HotelAssignment
  Change = Data.define(:room, :capacity, :off) do
    def reserved? = off && !room.purpose_auto?
  end

  attr_reader :name

  def self.listed
    @listed ||= YAML.load_file(Hallway::LAYOUT_FILE).fetch("assignment").fetch("capacities").each_with_object({}) do |(capacity, numbers), listed|
      Hallway.parse_numbers(numbers).each { |number| listed[number.to_i] = capacity }
    end
  end

  def initialize(rooms = nil)
    @rooms = rooms || Room.includes(:hallway).to_a
    @name = YAML.load_file(Hallway::LAYOUT_FILE).dig("assignment", "name")
  end

  def changes
    @changes ||= @rooms.filter_map do |room|
      next if room.purpose_matrimonio_area?

      capacity = listed_capacity(room)
      if capacity.nil?
        Change.new(room: room, capacity: room.capacity, off: true) unless room.purpose_fuera_de_uso?
      elsif capacity != room.capacity
        Change.new(room: room, capacity: capacity, off: false)
      end
    end
  end

  def off_changes = changes.select(&:off)

  def capacity_changes = changes.reject(&:off)

  def still_off
    @still_off ||= @rooms.select { |room| room.purpose_fuera_de_uso? && listed_capacity(room) }
  end

  def missing
    @missing ||= self.class.listed.keys - @rooms.filter_map { |room| room.number.to_i if numeric?(room) }
  end

  def beds_before
    @rooms.reject(&:purpose_fuera_de_uso?).sum(&:capacity)
  end

  def beds_after
    in_use_after.sum { |room| room.purpose_matrimonio_area? ? room.capacity : listed_capacity(room) }
  end

  def rooms_after
    in_use_after.size
  end

  def crowded
    @crowded ||= begin
      sleeping = Participant.where(room: changes.map { |change| change.room.number }).group(:room).count
      held = BedHold.where(room_id: changes.map { |change| change.room.id }).group(:room_id).count
      changes.filter_map do |change|
        people = sleeping.fetch(change.room.number, 0) + held.fetch(change.room.id, 0)
        [ change, people ] if people > (change.off ? 0 : change.capacity)
      end
    end
  end

  def apply!
    Room.transaction do
      changes.each do |change|
        change.off ? change.room.update!(purpose: :fuera_de_uso) : change.room.update!(capacity: change.capacity)
      end
    end
    changes.size
  end

  private
    def numeric?(room) = room.number.match?(/\A\d+\z/)

    def listed_capacity(room)
      self.class.listed[room.number.to_i] if numeric?(room)
    end

    def in_use_after
      @rooms.select { |room| (room.purpose_matrimonio_area? || listed_capacity(room)) && !still_off.include?(room) }
    end
end
