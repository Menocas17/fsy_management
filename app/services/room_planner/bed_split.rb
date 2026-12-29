class RoomPlanner
  class BedSplit
    attr_reader :missing

    def initialize(jovenes:, adults:, logistics:, locked:, capacities:)
      @capacities = capacities.select { |capacity, count| capacity >= 2 && count.positive? }
      @locked = locked + capacities.fetch(1, 0)
      total = @capacities.sum { |capacity, count| capacity * count }
      limit = adults + @capacities.keys.max.to_i
      reachable = reachable_sums(limit)
      @missing, @adult_beds = (0..limit).filter_map do |beds|
        next if reachable[beds].zero?

        short = [ adults - @locked - beds, 0 ].max
        left_logistics = [ short, logistics ].min
        unstaffed = adults > logistics && (@locked + beds).zero? ? 1 : 0
        [ [ unstaffed, [ jovenes - total + beds, 0 ].max, short - left_logistics, left_logistics ], beds ]
      end.min
    end

    def adult_rooms(current)
      start = { 0 => [ 0, {} ] }
      options = @capacities.reduce(start) do |found, (capacity, count)|
        found.each_with_object({}) do |(beds, (moved, rooms)), sums|
          (0..count).each do |number|
            sum = beds + number * capacity
            break if sum > @adult_beds

            moves = moved + (number - current.fetch(capacity, 0)).abs
            sums[sum] = [ moves, rooms.merge(capacity => number) ] if sums[sum].nil? || moves < sums[sum].first
          end
        end
      end
      options.fetch(@adult_beds).last
    end

    private
      def reachable_sums(limit)
        mask = (1 << (limit + 1)) - 1
        @capacities.reduce(1) do |sums, (capacity, count)|
          step = 1
          while count.positive?
            taken = [ step, count ].min
            sums = (sums | (sums << (capacity * taken))) & mask
            count -= taken
            step *= 2
          end
          sums
        end
      end
  end
end
