class HotelSummary
  Meal = Struct.new(:activity, :people, :diets, keyword_init: true)
  Hall = Struct.new(:name, :rooms, :rooms_used, :beds, :beds_used, keyword_init: true) do
    def beds_free = [ beds - beds_used, 0 ].max
  end

  def meals_by_day
    attendance = MealAttendance.new
    Activity.category_comida.chronological.map { |activity|
      Meal.new(activity: activity, people: attendance.people(activity), diets: attendance.diets(activity))
    }.group_by { |meal| meal.activity.day }
  end

  def halls
    @halls ||= begin
      hallways = Hallway.ordered.includes(:rooms).to_a
      occupancy = HotelOccupancy.new(hallways.flat_map(&:rooms))
      hallways.filter_map do |hallway|
        rooms = hallway.rooms.reject { |room| occupancy.state(room.number) == "off" }
        next if rooms.empty?

        taken = rooms.map { |room| occupancy.taken(room.number) }
        Hall.new(name: hallway.name, rooms: rooms.size, rooms_used: taken.count(&:positive?), beds: rooms.sum(&:capacity), beds_used: taken.sum)
      end
    end
  end

  def total
    Hall.new(name: "Total", **%i[rooms rooms_used beds beds_used].index_with { |figure| halls.sum(&figure) })
  end
end
