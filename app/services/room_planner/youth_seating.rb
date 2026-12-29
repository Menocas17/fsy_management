class RoomPlanner
  class YouthSeating
    LONE = 10**17
    SPLIT = 3 * 10**15
    GAP = 10**15
    PAIR = 10**13
    LONE_MEMBER = 10**11
    MIXED = 10**9
    AWAY = 10**6
    ROOM = 10**4
    BUDGET = 30_000
    MAX_SWAPS = 30
    UNREACHED = 1 << 62

    def initialize(groups:, rooms:, positions:, homes:, random:)
      @groups = groups
      @rooms = rooms
      @positions = positions
      @homes = homes
      @random = random
      @total = groups.sum(&:size)
      @largest = rooms.map(&:capacity).max.to_i
      @left_after = rooms.map(&:capacity).reverse.reduce([ 0 ]) { |sums, capacity| sums << sums.last + capacity }.reverse
    end

    def call
      best = @groups
      cost, sizes = seat(best)
      swaps.times do
        break if cost < LONE_MEMBER

        one, other = Array.new(2) { @random.rand(best.size) }
        next if one == other || (@homes.empty? && best[one].size == best[other].size)

        order = best.dup
        order[one], order[other] = order[other], order[one]
        new_cost, new_sizes = seat(order)
        best, cost, sizes = order, new_cost, new_sizes if new_cost < cost
      end
      people = best.flatten(1)
      @rooms.zip(sizes).filter_map { |room, size| [ room, people.shift(size) ] if size.positive? }
    end

    private
      def swaps
        return 0 if @groups.size < 2

        slack = [ @left_after.first - @total, @total ].min
        (BUDGET / (@rooms.size * (slack + 1))).clamp(6, MAX_SWAPS)
      end

      def seat(order)
        starts, homes, aways = [], [], {}
        order.each { |group| group.each_index { |index| starts << index; homes << @homes[group.first.company_id] } }
        ends = order.flat_map { |group| group.size.downto(1).to_a }
        table = Array.new(@total) { |from| (0..[ @largest, @total - from ].min).map { |size| room_cost(ends, from, size) } }
        costs = Array.new(@total + 1, UNREACHED)
        costs[0] = 0
        choices = @rooms.each_with_index.map { |room, index| costs, choice = pass(room, index, costs, starts, homes, table, aways); choice }
        [ costs[@total], trace(choices) ]
      end

      def pass(room, index, costs, starts, homes, table, aways)
        jump = index.positive? ? jump_cost(@rooms[index - 1], room) : 0
        needed = @total - @left_after[index + 1]
        away = @homes.any? && (aways[room.hallway_id] ||= homes.reduce([ 0 ]) { |sums, home| sums << sums.last + (home && home != room.hallway_id ? AWAY : 0) })
        after = Array.new(@total + 1, UNREACHED)
        choice = Array.new(@total + 1, 0)
        costs.each_with_index do |cost, from|
          next if cost == UNREACHED

          cost += jump if from < @total && starts[from].positive?
          empty = from < @total && starts[from].positive? ? cost + GAP : cost
          if from >= needed && empty < after[from]
            after[from] = empty
            choice[from] = 0
          end
          row = table[from] or next
          size = [ needed - from, 1 ].max
          last = [ room.capacity, @total - from ].min
          while size <= last
            sum = cost + row[size] + index
            sum += away[from + size] - away[from] if away
            if sum < after[from + size]
              after[from + size] = sum
              choice[from + size] = size
            end
            size += 1
          end
        end
        [ after, choice ]
      end

      def jump_cost(before, room)
        return SPLIT if before.hallway_id != room.hallway_id

        @positions[room.id] - @positions[before.id] > 1 ? GAP : 0
      end

      def trace(choices)
        left = @total
        choices.reverse.map { |choice| choice[left].tap { |size| left -= size } }.reverse
      end

      def room_cost(ends, from, size)
        return 0 if size.zero?

        pieces = 0
        lone_members = 0
        left = size
        while left.positive?
          piece = [ ends[from], left ].min
          pieces += 1
          lone_members += 1 if piece == 1
          from += piece
          left -= piece
        end
        cost = ROOM + (pieces - 1) * MIXED
        cost += lone_members * LONE_MEMBER if pieces > 1
        return cost + LONE if size == 1

        size == 2 ? cost + PAIR : cost
      end
  end
end
