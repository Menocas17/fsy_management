class RoomPlanner
  class BedBalancer
    GROUPS = %i[joven adulto].product(RoomPlanner::GENDERS).freeze
    MAX_DEPTH = 5
    WIDTH = 60
    MISSING = 1_000_000

    State = Struct.new(:rooms, :beds, :moved, :crossed)

    def initialize(people:, logistics:, beds:, rooms:)
      @people = people
      @logistics = logistics
      @beds = beds
      @rooms = rooms
    end

    def call
      state = State.new(@rooms.dup, GROUPS.index_with { |group| @beds.fetch(group, 0) }, 0, 0)
      while missing(state).positive? && (better = improve(state))
        state = better
      end
      changes_to(state)
    end

    private
      def improve(start)
        goal = missing(start)
        seen = Set[start.rooms]
        frontier = [ start ]
        MAX_DEPTH.times do
          frontier = frontier.flat_map { |state| moves_from(state) }.select { |state| seen.add?(state.rooms) }.sort_by { |state| cost(state) }.first(WIDTH)
          return if frontier.empty?
          return frontier.first if missing(frontier.first) < goal
        end
        nil
      end

      def moves_from(state)
        short = GROUPS.select { |group| lacking(state, group).positive? }
        state.rooms.flat_map do |(from, capacity), count|
          next [] unless count.positive?

          short.filter_map do |to|
            next if from == to || (to.first == :joven && capacity < 2)

            rooms = state.rooms.merge([ from, capacity ] => count - 1, [ to, capacity ] => state.rooms.fetch([ to, capacity ], 0) + 1)
            rooms.delete_if { |_, left| left.zero? }
            beds = state.beds.merge(to => state.beds[to] + capacity)
            beds[from] -= capacity if from
            State.new(rooms, beds, state.moved + 1, state.crossed + (from && from.last != to.last ? 1 : 0))
          end
        end
      end

      def without_staff_room(state)
        GROUPS.count do |group|
          group.first == :adulto && state.beds[group].zero? && @people.fetch(group, 0) > @logistics.fetch(group.last, 0)
        end
      end

      def lacking(state, group) = [ @people.fetch(group, 0) - state.beds[group], 0 ].max

      def missing(state)
        without_staff_room(state) * MISSING**3 + GROUPS.sum do |group|
          count = lacking(state, group)
          next count * MISSING * MISSING if group.first == :joven

          logistics = [ count, @logistics.fetch(group.last, 0) ].min
          (count - logistics) * MISSING + logistics
        end
      end

      def cost(state) = [ missing(state), state.crossed, state.moved ]

      def changes_to(state)
        keys = @rooms.keys | state.rooms.keys
        keys.map(&:last).uniq.flat_map do |capacity|
          difference = ->(group) { state.rooms.fetch([ group, capacity ], 0) - @rooms.fetch([ group, capacity ], 0) }
          givers = [ nil, *GROUPS ].flat_map { |group| [ group ] * [ -difference.(group), 0 ].max }
          GROUPS.flat_map { |group| [ group ] * [ difference.(group), 0 ].max }.map do |to|
            from = givers.min_by { |group| group && group.last != to.last ? 1 : 0 }
            givers.delete_at(givers.index(from))
            [ from, capacity, to ]
          end
        end
      end
  end
end
