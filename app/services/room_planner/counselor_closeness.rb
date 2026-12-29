class RoomPlanner
  class CounselorCloseness
    FAR = 300
    ROUNDS = 8

    def initialize(slots:, distances:, border_rooms: Set.new)
      @slots = slots
      @distances = distances
      @border_rooms = border_rooms
      @costs = {}.compare_by_identity
    end

    def improve
      GENDERS.each do |gender|
        index(gender)
        next if @seats.empty?

        ROUNDS.times { break if [ swap_companies, move_counselors, swap_rooms ].none? }
      end
    end

    def distances
      GENDERS.each_with_object({}) do |gender, all|
        index(gender)
        @seats.each { |person, slot| all[person] = away(@homes[person.company_id], slot) }
      end
    end

    private
      def index(gender)
        youth = @slots.select { |slot| slot.kind == :jovenes && slot.gender == gender }
        @homes = youth.flat_map { |slot| slot.occupants.map { |person| [ person.company_id, slot ] } }
                      .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
        @seats = (@slots - youth).each_with_object({}) do |slot, seats|
          slot.occupants.each { |person| seats[person] = slot if counselor?(person) && person.gender == gender && @homes.key?(person.company_id) }
        end
        @counselors = @seats.keys.group_by(&:company_id)
        @adult_slots = @seats.values.uniq | @slots.select { |slot| slot.gender == gender && slot.kind != :jovenes }
        @adult_slots = @adult_slots.reject { |slot| slot.fixed || !movable_kind?(slot) }
      end

      def movable_kind?(slot) = slot.room.purpose_auto? && !COUPLES.key?(slot.kind)

      def counselor?(person) = COUNSELOR_ROLES.include?(person.rol)

      def away(home, slot) = home.sum { |other| @distances.between(other.room, slot.room) }.fdiv(home.size)

      def cost(home, slot) = (@costs[home] ||= {}.compare_by_identity)[slot] ||= away(home, slot)**2

      def company_cost(company, home) = @counselors.fetch(company, []).sum { |person| cost(home, @seats[person]) }

      def swap_companies
        @homes.keys.compact.group_by { |company| @homes[company].size }.values.count { |companies| rearrange(companies) }.positive?
      end

      def rearrange(companies)
        homes = companies.map { |company| @homes[company] }
        costs = companies.map { |company| homes.map { |home| company_cost(company, home) } }
        places = Assignment.call(costs)
        return false unless costs.each_index.sum { |index| costs[index][index] - costs[index][places[index]] } > 1

        beds = companies.map { |company| beds_of(company) }
        people = beds.map { |own| own.map { |slot, index| slot.occupants[index] } }
        companies.each_index do |index|
          beds[places[index]].zip(people[index]) { |(slot, bed), person| slot.occupants[bed] = person }
          @homes[companies[index]] = homes[places[index]]
        end
        true
      end

      def beds_of(company)
        @homes[company].uniq.flat_map { |slot| slot.occupants.each_index.select { |index| slot.occupants[index].company_id == company }.map { |index| [ slot, index ] } }
      end

      def move_counselors
        moved = false
        @adult_slots.permutation(2) do |from, to|
          from.occupants.select { |person| @seats[person] }.each { |person| moved = true if come_nearer(person, from, to) }
        end
        moved
      end

      def come_nearer(person, from, to)
        gain = person_cost(person, from) - person_cost(person, to)
        return false unless gain > 1

        if to.free.positive? && from.occupants.many? { |other| counselor?(other) }
          from.occupants.delete(person)
          to.occupants << person
          @seats[person] = to
          return true
        end

        partner = to.occupants.select { |other| exchangeable?(other, from) }.max_by { |other| person_cost(other, to) - person_cost(other, from) }
        return false unless partner && gain + person_cost(partner, to) - person_cost(partner, from) > 1

        from.occupants[from.occupants.index(person)] = partner
        to.occupants[to.occupants.index(partner)] = person
        @seats[person] = to
        @seats[partner] = from if @seats[partner]
        true
      end

      def swap_rooms
        rooms = @adult_slots.reject { |slot| @border_rooms.include?(slot.room.id) }
        rooms.combination(2).count do |one, other|
          next if one.occupants.size > other.room.capacity || other.occupants.size > one.room.capacity

          now = room_cost(one.occupants, one) + room_cost(other.occupants, other)
          next unless now - room_cost(one.occupants, other) - room_cost(other.occupants, one) > 1

          one.occupants, other.occupants = other.occupants, one.occupants
          one.kind, other.kind = other.kind, one.kind
          [ one, other ].each { |slot| slot.occupants.each { |person| @seats[person] = slot if @seats[person] } }
          true
        end.positive?
      end

      def room_cost(people, slot) = people.sum { |person| person_cost(person, slot) }

      def exchangeable?(person, from)
        counselor?(person) || (LOGISTICS_ROLES.include?(person.rol) && !@border_rooms.include?(from.room.id))
      end

      def person_cost(person, slot) = @seats[person] ? cost(@homes[person.company_id], slot) : 0
  end
end
