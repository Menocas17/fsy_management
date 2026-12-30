class RoomPlanner
  class Distances
    ROOM_STEP = 28
    OTHER_HALLWAY = 60

    def initialize(hallways)
      @map = HotelMap.current
      @positions = hallways.flat_map(&:rooms).each_with_index.to_h { |room, index| [ room.id, index ] }
      @steps = Hash.new { |hash, key| hash[key] = {} }
    end

    def between(one, other) = @steps[one.id][other.id] ||= measure(one, other)

    private
      def measure(one, other)
        a, b = @map.room(one.number), @map.room(other.number)
        walk = a && b ? Math.hypot(a.x - b.x, a.y - b.y) : (@positions[one.id] - @positions[other.id]).abs * ROOM_STEP
        one.hallway_id == other.hallway_id ? walk : walk + OTHER_HALLWAY
      end
  end
end
