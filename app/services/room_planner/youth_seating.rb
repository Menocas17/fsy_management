class RoomPlanner
  class YouthSeating
    LONE = 10**17
    SPLIT = 3 * 10**15
    GAP = 10**15
    PAIR = 10**13
    LONE_MEMBER = 10**11
    MIXED = 10**9
    WALK = 10**3
    ROOM = 10**4
    HOMES_SWAPS = 24
    HOMES_ROUNDS = 6
    BUDGET = 30_000
    MAX_SWAPS = 30
    UNREACHED = 1 << 62

    def initialize(groups:, rooms:, positions:, homes:, distances:, random:)
      @groups = groups
      @rooms = rooms
      @positions = positions
      @homes = homes
      @distances = distances
      @random = random
      @total = groups.sum(&:size)
      @largest = rooms.map(&:capacity).max.to_i
      @left_after = rooms.map(&:capacity).reverse.reduce([ 0 ]) { |sums, capacity| sums << sums.last + capacity }.reverse
    end

    def call
      best = @groups
      cost, sizes = seat(best)
      best, cost, sizes = rearrange(best, cost, sizes) if @homes.any?
      tried = Set.new
      swaps.times do
        break if cost < LONE_MEMBER && @homes.empty?

        one, other = @homes.any? ? nearer_swap(best, sizes, tried) : Array.new(2) { @random.rand(best.size) }
        break if one.nil?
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
      def rearrange(order, cost, sizes)
        HOMES_ROUNDS.times do
          middles = middles_of(order, sizes)
          costs = order.map { |group| middles.map { |room| walk_cost(group, room) } }
          candidate = Assignment.call(costs).sort_by(&:last).map { |index, _| order[index] }
          new_cost, new_sizes = seat(candidate)
          break if new_cost >= cost

          order, cost, sizes = candidate, new_cost, new_sizes
        end
        [ order, cost, sizes ]
      end

      def middles_of(order, sizes)
        seats = sizes.each_with_index.flat_map { |size, index| [ index ] * size }
        from = 0
        order.map { |group| seats[from + group.size / 2].tap { from += group.size } }
      end

      def walk_cost(group, room) = (walks[group.first.company_id]&.at(room) || 0) * group.size

      def nearer_swap(order, sizes, tried)
        middles = middles_of(order, sizes)
        costs = order.map { |group| middles.map { |room| walk_cost(group, room) } }
        pairs = (0...order.size).to_a.combination(2).filter_map do |one, other|
          gain = costs[one][one] + costs[other][other] - costs[one][other] - costs[other][one]
          companies = [ order[one], order[other] ].map { |group| group.first.company_id }.to_set
          [ gain, one, other, companies ] if gain.positive? && tried.exclude?(companies)
        end
        _, one, other, companies = pairs.max_by(&:first)
        tried << companies if companies
        [ one, other ]
      end

      def walks
        @walks ||= @homes.transform_values { |home| @rooms.map { |room| (@distances.between(home, room)**2).to_i * WALK } }
      end

      def swaps
        return 0 if @groups.size < 2

        return HOMES_SWAPS if @homes.any?

        slack = [ @left_after.first - @total, @total ].min
        (BUDGET / (@rooms.size * (slack + 1))).clamp(6, MAX_SWAPS)
      end

      def seat(order)
        starts, homes = [], []
        order.each { |group| group.each_index { |index| starts << index; homes << walks[group.first.company_id] } }
        ends = order.flat_map { |group| group.size.downto(1).to_a }
        table = Array.new(@total) { |from| (0..[ @largest, @total - from ].min).map { |size| room_cost(ends, from, size) } }
        costs = Array.new(@total + 1, UNREACHED)
        costs[0] = 0
        choices = @rooms.each_with_index.map { |room, index| costs, choice = pass(room, index, costs, starts, homes, table); choice }
        [ costs[@total], trace(choices) ]
      end

      def pass(room, index, costs, starts, homes, table)
        jump = index.positive? ? jump_cost(@rooms[index - 1], room) : 0
        needed = @total - @left_after[index + 1]
        if @homes.any?
          sum = 0
          away = [ 0 ] + homes.map { |row| row ? sum += row[index] : sum }
        end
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
