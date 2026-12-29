class RoomPlanner
  class CompanyOrder
    ROUNDS = 12

    def initialize(groups:, rooms:, homes:, distances:)
      @groups = groups
      @homes = homes
      @distances = distances
      beds = rooms.sum(&:capacity)
      people = groups.sum(&:size)
      @seats = rooms.flat_map { |room| [ room ] * room.capacity }
      @spread = beds.fdiv([ people, 1 ].max)
    end

    def call
      return @groups if @homes.empty?

      best, best_cost = @groups, total(@groups)
      ROUNDS.times do
        order = improve(best)
        cost = total(order)
        break if cost >= best_cost

        best, best_cost = order, cost
      end
      best
    end

    private
      def places(order)
        from = 0
        order.map { |group| @seats[((from + group.size / 2) * @spread).to_i.clamp(0, @seats.size - 1)].tap { from += group.size } }
      end

      def total(order) = order.zip(places(order)).sum { |group, room| cost(group, room) }

      def cost(group, room)
        home = @homes[group.first.company_id]
        home ? @distances.between(home, room)**2 : 0
      end

      def improve(order)
        rooms = places(order)
        Assignment.call(order.map { |group| rooms.map { |room| cost(group, room) } }).sort_by(&:last).map { |index, _| order[index] }
      end
  end
end
