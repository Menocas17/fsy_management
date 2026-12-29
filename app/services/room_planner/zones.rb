class RoomPlanner
  class Zones
    Result = Struct.new(:genders, :released, :missing)
    Layout = Struct.new(:given, :first, :cut)
    Given = Struct.new(:genders, :beds, :sequences, :breaks, :strangers)
    PURPOSE_GROUPS = { "coordinacion" => :coordination, "comite_logistica" => :logistics }.freeze
    OTHER = { "M" => "H", "H" => "M" }.freeze
    KEPT = 3
    COMMITTEE_OPTIONS = 16
    EXHAUSTIVE = 4_000

    def initialize(hallways:, taken:, fixed:, needs:)
      @needs = needs
      @fixed = fixed
      @halls = hallways.filter_map do |hall|
        rooms = hall.rooms.select { |room| fixed.key?(room.id) || (!taken.include?(room.id) && (room.purpose_auto? || PURPOSE_GROUPS.key?(room.purpose))) }
        [ hall, rooms ] if rooms.any?
      end
      @reserved = @halls.flat_map(&:last).select { |room| PURPOSE_GROUPS.key?(room.purpose) && !fixed.key?(room.id) }
      @splits = {}
    end

    def call
      best = zone([])
      return best if best.missing.sum.zero? || @reserved.empty?

      ids = @reserved.map(&:id)
      return (0..ids.size).flat_map { |count| ids.combination(count).to_a }.map { |some| zone(some) }.min_by { |found| [ found.missing, found.released.size ] } if ids.size <= KEPT

      while (pending = ids - best.released).any?
        option = (pending.map { |id| [ id ] } << pending).map { |some| zone(best.released + some) }.min_by { |found| [ found.missing, found.released.size ] }
        break unless (option.missing <=> best.missing).negative?

        best = option
      end
      best.released.each do |id|
        option = zone(best.released - [ id ])
        best = option if option.missing == best.missing
      end
      best
    end

    private
      def zone(released)
        @released = released
        @open_reserved = @reserved.reject { |room| released.include?(room.id) }
        decided = @halls.select { |hall, rooms| hall.gender || rooms.any? { |room| @fixed.key?(room.id) } }
        committee = (@halls - decided).select { |_, rooms| rooms.all? { |room| reserved?(room) } }
        @automatic = @halls - decided - committee
        @given_halls = @halls - @automatic
        index_automatic_rooms

        base = decided.reduce({}) { |genders, (hall, rooms)| genders.merge(decided_genders(hall, rooms)) }
        givens = committee_options(committee).map { |option| given(base.merge(option)) }
        layouts = best_of(givens.flat_map { |option| cuts(option) })
        while missing(layouts.first).sum.positive? && (extended = best_of(layouts + intrusions(layouts, decided))).first != layouts.first
          layouts = extended
        end
        best = layouts.first
        genders = @halls.flat_map(&:last).to_h { |room| [ room.id, gender_of(best, room) ] }
        Result.new(genders, released, missing(best))
      end

      def reserved?(room) = PURPOSE_GROUPS.key?(room.purpose) && !@released.include?(room.id) && !@fixed.key?(room.id)

      def index_automatic_rooms
        @rooms = @automatic.flat_map(&:last)
        @index = @rooms.each_with_index.to_h { |room, index| [ room.id, index ] }
        @prefixes = @rooms.each_with_object([ {} ]) do |room, prefixes|
          prefixes << (reserved?(room) ? prefixes.last : prefixes.last.merge(room.capacity => prefixes.last.fetch(room.capacity, 0) + 1))
        end
      end

      def given(genders)
        beds = GENDERS.index_with { Hash.new(0) }
        sequences = @given_halls.to_h do |hall, rooms|
          rooms.each { |room| beds[genders[room.id]][room.capacity] += 1 unless reserved?(room) || @fixed.key?(room.id) }
          [ hall, runs(rooms.map { |room| @fixed[room.id]&.first || genders[room.id] }) ]
        end
        strangers = @given_halls.sum do |hall, rooms|
          rooms.count { |room| (hall.gender || @fixed[room.id]&.first || genders[room.id]) != genders[room.id] }
        end
        Given.new(genders, beds, sequences, sequences.values.sum { |sequence| [ sequence.size - 2, 0 ].max }, strangers)
      end

      def splits(rooms)
        GENDERS.flat_map do |first|
          rooms.size.downto(1).map { |cut| rooms.each_with_index.to_h { |room, index| [ room.id, index < cut ? first : OTHER[first] ] } }
        end
      end

      def decided_genders(hall, rooms)
        return rooms.to_h { |room| [ room.id, hall.gender ] } if hall.gender

        splits(rooms).min_by.with_index do |genders, index|
          [ rooms.count { |room| @fixed.key?(room.id) && @fixed[room.id].first != genders[room.id] }, genders.values.uniq.size, index ]
        end
      end

      def committee_options(halls)
        halls.reduce([ {} ]) do |options, (_, rooms)|
          options.flat_map { |option| splits(rooms).map { |genders| option.merge(genders) } }.uniq
                 .sort_by.with_index { |genders, index| [ -seated_in_reserved { |room| genders[room.id] }, index ] }.first(COMMITTEE_OPTIONS)
        end
      end

      def intrusions(layouts, halls)
        if halls.reduce(layouts.size * cuts(nil).size) { |total, (_, rooms)| total * rooms.size * 2 } <= EXHAUSTIVE
          every = halls.reduce([ {} ]) { |options, (_, rooms)| options.product(splits(rooms)).map { |one, other| one.merge(other) } }
          return layouts.map(&:given).uniq.flat_map { |own| every.flat_map { |genders| cuts(given(own.genders.merge(genders))) } }
        end

        others = layouts.flat_map do |layout|
          halls.flat_map { |_, rooms| splits(rooms).map { |genders| [ layout, given(layout.given.genders.merge(genders)) ] } }
        end
        closest = best_of(others.map { |layout, given| Layout.new(given, layout.first, layout.cut) })
        closest + closest.flat_map { |layout| cuts(layout.given) }
      end

      def cuts(given) = GENDERS.flat_map { |first| (0..@rooms.size).map { |cut| Layout.new(given, first, cut) } }

      def best_of(layouts)
        groups = layouts.group_by { |layout| [ layout.given.breaks, missing(layout), -seated_in_reserved { |room| gender_of(layout, room) } ] }
        kept = []
        groups.sort_by(&:first).each do |_, group|
          group.group_by { |layout| neatness(layout) }.sort_by(&:first).each do |_, tied|
            kept.concat(tied.sort_by.with_index { |layout, index| [ *crowding(layout), index ] })
            return kept.first(KEPT) if kept.size >= KEPT
          end
        end
        kept
      end

      def gender_of(layout, room)
        index = @index[room.id]
        return layout.given.genders[room.id] unless index

        index < layout.cut ? layout.first : OTHER[layout.first]
      end

      def runs(genders) = genders.compact.chunk_while { |one, other| one == other }.map(&:first)

      def neatness(layout)
        sequences = @halls.map do |hall, rooms|
          layout.given.sequences[hall] || runs([ gender_of(layout, rooms.first), gender_of(layout, rooms.last) ])
        end
        [ layout.given.strangers, runs(sequences.flatten).size, sequences.count { |genders| genders.size > 1 } ]
      end

      def crowding(layout)
        beds = GENDERS.index_with { [ 0, 0 ] }
        @halls.each do |hall, rooms|
          usable = rooms.reject { |room| reserved?(room) || @fixed.key?(room.id) }
          usable.group_by { |room| gender_of(layout, room) }.each do |gender, own|
            staff = own.size >= STAFF_ROOM_FROM ? [ own.first, (own.last if hall.long? && own.size == rooms.size) ].compact.uniq : []
            beds[gender][0] += staff.sum(&:capacity)
            beds[gender][1] += (own - staff).sum(&:capacity)
          end
        end
        rest = beds.to_h do |gender, (for_staff, others)|
          [ gender, others - [ adults(gender) - locked_beds(layout, gender) - for_staff, 0 ].max ]
        end
        [ rest.sum { |gender, count| [ @needs[gender][:jovenes] - count, 0 ].max }, rest.map { |gender, count| @needs[gender][:roomy].fdiv([ count, 1 ].max) }.max ]
      end

      def adults(gender) = @needs[gender].values_at(:coordination, :logistics, :counselors).sum

      def seated_in_reserved(&gender_of) = GENDERS.sum { |gender| reserved_use(gender, &gender_of).last }

      def reserved_use(gender)
        left = @needs[gender].slice(:coordination, :logistics)
        @open_reserved.reduce([ 0, 0 ]) do |(beds, seated), room|
          group = PURPOSE_GROUPS[room.purpose]
          next [ beds, seated ] if yield(room) != gender || left[group].zero?

          here = [ left[group], room.capacity ].min
          left[group] -= here
          [ beds + room.capacity, seated + here ]
        end
      end

      def locked_beds(layout, gender)
        reserved_use(gender) { |room| gender_of(layout, room) }.first + @fixed.values.sum { |own, free| own == gender ? free : 0 }
      end

      def missing(layout)
        GENDERS.map do |gender|
          before = @prefixes[layout.cut]
          automatic = layout.first == gender ? before : @prefixes.last.merge(before) { |_, all, used| all - used }
          beds = layout.given.beds[gender].merge(automatic) { |_, one, other| one + other }
          locked = locked_beds(layout, gender)
          @splits[[ gender, locked, beds ]] ||=
            BedSplit.new(jovenes: @needs[gender][:jovenes], adults: adults(gender), logistics: @needs[gender][:logistics],
                         locked: locked, capacities: beds).missing
        end.transpose.map(&:sum)
      end
  end
end
