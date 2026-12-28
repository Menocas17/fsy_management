class RoomPlanner
  TRIALS = 12
  STAFF_ROOM_FROM = 3
  GENDERS = %w[M H].freeze
  COUNSELOR_ROLES = %w[consejero].freeze
  COORDINATION_ROLES = %w[coordinador auxiliar consejero_asistente].freeze
  LOGISTICS_ROLES = %w[logistica].freeze
  ADULT_ROLES = (COUNSELOR_ROLES + COORDINATION_ROLES + LOGISTICS_ROLES).freeze
  COUPLES = { direccion: "director", logistica: "director_logistica" }.freeze
  PLANNED_ROLES = Participant.rols.keys.freeze
  BROKEN_RULE_COST = 5_000
  UNPLACED_JOVEN_COST = 100_000_000
  UNPLACED_STAFF_COST = 1_000_000
  UNPLACED_LOGISTICS_COST = 10_000
  CONDITION_TARGETS = 40
  REPAIRED_TRIALS = 3
  MIXED_ROOM_COST = 10

  Rule = Struct.new(:number, :kind, :a, :b)

  Slot = Struct.new(:room, :hallway, :kind, :gender, :occupants, :spill, :fixed, keyword_init: true) do
    def free = room.capacity - occupants.size
    def companies = occupants.map(&:company_id).uniq
    def mixed? = kind == :jovenes && companies.size > 1
    def lone? = kind == :jovenes && occupants.size == 1
  end

  class Plan
    attr_reader :seed, :slots, :unplaced, :warnings, :arrived_only, :broken_rules, :kept_ids, :condition_cost
    attr_accessor :condition_results, :people

    def initialize(seed:, slots:, unplaced:, warnings:, arrived_only:, broken_rules: [], kept_ids: [], condition_cost: 0)
      @kept_ids = kept_ids
      @condition_cost = condition_cost
      @condition_results = []
      @people = []
      @seed = seed
      @slots = slots
      @unplaced = unplaced
      @warnings = warnings
      @arrived_only = arrived_only
      @broken_rules = broken_rules
    end

    def assignments
      @assignments ||= slots.values.each_with_object({}) do |slot, map|
        slot.occupants.each { |person| map[person.id] = slot.room.number }
      end
    end

    def slot_for(room) = slots[room.id]
    def placed_count = assignments.size
    def rooms_used = slots.size
    def mixed_rooms = slots.values.count(&:mixed?)
    def lone_rooms = slots.values.count(&:lone?)
    def spill_rooms = slots.values.count(&:spill)
    def jovenes_slots = slots.values.select { |slot| slot.kind == :jovenes }

    def kept_outside = people.select { |person| kept_ids.include?(person.id) && !assignments.key?(person.id) }

    def split_companies
      jovenes_slots.flat_map { |slot| slot.occupants.map { |person| [ person.company_id, slot.gender, slot.hallway.id ] } }
                   .uniq.group_by { |company_id, gender, _| [ company_id, gender ] }
                   .count { |(company_id, _), halls| company_id && halls.size > 1 }
    end

    def apply!
      now = Time.current
      Participant.transaction do
        changed = Participant.where.not(id: assignments.keys + kept_ids).where.not(room: [ nil, "" ]).update_all(room: nil, updated_at: now)
        assignments.group_by(&:last).each do |number, pairs|
          changed += Participant.where(id: pairs.map(&:first)).where("room IS DISTINCT FROM ?", number)
                                .update_all(room: number, updated_at: now)
        end
        changed
      end
    end

    def score
      @score ||= unplaced.sum { |person, _| unplaced_cost(person) } + lone_rooms * 1_000 + spill_rooms * 100 + mixed_rooms * 10 +
                 split_companies * 4 + rooms_used + broken_rules.size * BROKEN_RULE_COST + condition_cost
    end

    private
      def unplaced_cost(person)
        return UNPLACED_JOVEN_COST if person.joven?

        LOGISTICS_ROLES.include?(person.rol) ? UNPLACED_LOGISTICS_COST : UNPLACED_STAFF_COST
      end
  end

  def self.people(arrived_only: false)
    jovenes = Participant.joven
    jovenes = jovenes.where(id: Checkin.select(:participant_id)) if arrived_only
    staff = Participant.where(rol: PLANNED_ROLES - [ "joven" ])
    jovenes.or(staff).includes(:company).order(:first_name, :last_name, :id).to_a
  end

  def self.fingerprint(arrived_only: false, keep_staff: false)
    people = self.people(arrived_only: arrived_only).map do |person|
      [ person.id, person.rol, person.gender, person.company_id, (person.room if keep_staff && !person.joven?) ]
    end
    rooms = Room.order(:id).pluck(:id, :hallway_id, :capacity, :purpose, :position)
    halls = Hallway.order(:id).pluck(:id, :gender, :long, :position)
    rules = RoomRule.order(:number).pluck(:number, :kind, :participant_id, :other_id)
    conditions = RoomCondition.enabled.order(:number).pluck(:number, :updated_at)
    Digest::SHA256.hexdigest([ people, rooms, halls, rules, conditions ].to_json)[0, 16]
  end

  def initialize(seed: nil, arrived_only: false, keep_staff: false, hallways: nil, people: nil, rules: nil, conditions: nil)
    @seed = seed&.to_i
    @arrived_only = arrived_only
    @hallways = hallways || Hallway.ordered.includes(:rooms).to_a
    @everyone = people || self.class.people(arrived_only: arrived_only)
    @without_gender, @people = @everyone.partition { |person| person.gender.nil? }
    @fixed = {}
    @kept_ids = []
    if keep_staff
      rooms = @hallways.flat_map(&:rooms).index_by(&:number)
      kept = @people.select { |person| !person.joven? && person.room.present? && !rooms[person.room]&.purpose_matrimonio_area? }
      @kept_ids = kept.map(&:id)
      @fixed = kept.select { |person| rooms[person.room] }.group_by { |person| rooms[person.room].id }
      @people -= kept
    end
    @rules = (rules || RoomRule.for_planning(@people.map(&:id))).map do |rule|
      rule.is_a?(Rule) ? rule : Rule.new(rule.number, rule.kind, rule.participant_id, rule.other_id)
    end
    conditions ||= RoomCondition.enabled.ordered.to_a
    @evaluator = RoomConditionEvaluator.new(conditions: conditions, planned_ids: @people.map(&:id), hallways: @hallways) if conditions.any?
  end

  def call
    random = Random.new(@seed || 0)
    attempts = Array.new(TRIALS) do |index|
      Attempt.new(hallways: @hallways, people: @people, random: Random.new(random.rand(2**31)),
                  shuffle: !(@seed.nil? && index.zero?), rules: @rules, fixed: @fixed, evaluator: @evaluator).run
    end
    complete = attempts.select(&:complete?)
    attempts = complete.any? ? complete : attempts.min_by(REPAIRED_TRIALS, &:missing_cost)
    attempts.each(&:finish)
    if @evaluator
      attempts = attempts.sort_by.with_index { |attempt, index| [ attempt.result[:plan_score], index ] }.first(REPAIRED_TRIALS)
      attempts.each(&:repair_conditions)
    end
    best = attempts.map(&:result).min_by { |attempt| attempt[:plan_score] }
    plan = Plan.new(seed: @seed, slots: best[:slots], unplaced: best[:unplaced], warnings: best[:warnings], arrived_only: @arrived_only,
                    broken_rules: best[:broken_rules], kept_ids: @kept_ids, condition_cost: best[:condition_cost])
    plan.condition_results = @evaluator.results(best[:slots].values) if @evaluator
    account_for_everyone(plan)
    plan
  end

  private def account_for_everyone(plan)
    plan.people = @everyone
    @without_gender.each { |person| plan.unplaced << [ person, "Su ficha no dice si es hombre o mujer" ] unless @kept_ids.include?(person.id) }
    known = (plan.assignments.keys + plan.unplaced.map { |person, _| person.id } + @kept_ids).to_set
    @everyone.each { |person| plan.unplaced << [ person, "No se le encontró cuarto: asígnaselo a mano" ] unless known.include?(person.id) }
  end

  class Attempt
    def initialize(hallways:, people:, random:, shuffle:, rules: [], fixed: {}, evaluator: nil)
      @fixed = fixed
      @evaluator = evaluator
      @hallways = hallways
      @hall_by_id = hallways.index_by(&:id)
      @room_order = hallways.flat_map(&:rooms).each_with_index.to_h { |room, index| [ room.id, index ] }
      @people = people
      @people_by_id = people.index_by(&:id)
      @by_gender = people.group_by { |person| [ person.joven? ? :joven : person.rol, person.gender ] }
      @adults = GENDERS.to_h { |gender| [ gender, people.select { |person| ADULT_ROLES.include?(person.rol) && person.gender == gender } ] }
      @random = random
      @shuffle = shuffle
      @slots = {}
      @spill_staff = []
      @unplaced = []
      @warnings = []
      @rules = rules
      @broken_rules = []
    end

    def run
      seat_fixed
      plan_couples
      seat_marked
      @halls_by_gender = allocate_hallways
      @spare_rooms = spare_rooms
      GENDERS.each { |gender| plan_gender(gender, @halls_by_gender) }
      GENDERS.each { |gender| seat_leftover_adults(gender, @halls_by_gender) }
      self
    end

    def complete? = @unplaced.empty?

    def missing_cost = Plan.new(seed: nil, slots: @slots, unplaced: @unplaced, warnings: [], arrived_only: false).score

    def finish
      use_every_bed
      warn_hallways_without_staff
      warn_lone
      warn_missing_beds
      label_adult_rooms
      enforce_rules
      score!
    end

    def repair_conditions
      enforce_conditions
      score!
    end

    attr_reader :result


    private
      def score!
        condition_cost = conditions_cost
        plan = Plan.new(seed: nil, slots: @slots, unplaced: @unplaced, warnings: @warnings, arrived_only: false, broken_rules: @broken_rules,
                        condition_cost: condition_cost)
        @result = { slots: @slots, unplaced: @unplaced, warnings: @warnings, plan_score: plan.score, broken_rules: @broken_rules,
                    condition_cost: condition_cost }
        self
      end

      def jovenes(gender) = @by_gender.fetch([ :joven, gender ], [])
      def taken?(room) = @slots.key?(room.id)
      def adult_slot?(slot) = !%i[jovenes direccion logistica].include?(slot.kind)
      def gender_word(gender, staff: false) = staff ? (gender == "M" ? "el staff (mujeres)" : "el staff (hombres)") : (gender == "M" ? "mujeres" : "hombres")

      def general_rooms(hall) = (@general_rooms ||= {})[hall.id] ||= hall.rooms.select(&:purpose_auto?)

      def shuffled(list)
        @shuffle ? list.shuffle(random: @random) : list
      end

      def allocate_hallways
        result = { "M" => [], "H" => [], spare: [] }
        @hallways.each { |hall| result[hall.gender] << hall if hall.gender }
        deficit = GENDERS.to_h { |gender| [ gender, jovenes(gender).size + @adults[gender].size - result[gender].sum { |hall| hall_beds(hall) } ] }
        @hallways.reject(&:gender).each do |hall|
          gender = fixed_gender(hall) || GENDERS.find { |candidate| deficit[candidate].positive? }
          if gender
            result[gender] << hall
            deficit[gender] -= hall_beds(hall)
          else
            result[:spare] << hall
          end
        end
        result
      end

      def fixed_gender(hall)
        genders = @slots.values.select { |slot| slot.fixed && slot.hallway == hall && slot.gender }.map(&:gender).uniq
        genders.first if genders.one?
      end

      def seat_fixed
        @fixed.each do |room_id, people|
          room = @hallways.flat_map(&:rooms).find { |candidate| candidate.id == room_id }
          kind = COUPLES.find { |_, rol| people.all? { |person| person.rol == rol } }&.first || :staff
          gender = kind == :staff ? people.map(&:gender).tally.max_by(&:last).first : nil
          open_slot(room, kind, gender).tap { |slot| slot.fixed = true }.occupants.concat(people)
        end
        @fixed_anchor = @fixed.values.flatten.select { |person| COUNSELOR_ROLES.include?(person.rol) && person.company_id }
                              .each_with_object({}) do |person, map|
          room = @slots.values.find { |slot| slot.occupants.include?(person) }.room
          key = [ person.company_id, person.gender ]
          map[key] = [ map[key], [ @room_order[room.id], room.hallway_id ] ].compact.min
        end
      end

      def hall_beds(hall) = general_rooms(hall).reject { |room| taken?(room) }.sum(&:capacity)

      def spare_rooms
        free = @hallways.flat_map { |hall| general_rooms(hall) }.reject { |room| taken?(room) }
        return 0 if free.empty?

        size = free.sum(&:capacity).fdiv(free.size)
        needed = GENDERS.sum { |gender| jovenes(gender).size.fdiv(size).ceil + @adults[gender].size.fdiv(size).ceil }
        free.size - needed
      end

      def youth_capacity(hall)
        rooms = general_rooms(hall).reject { |room| taken?(room) }
        staff = rooms.size >= STAFF_ROOM_FROM ? [ rooms.first, (rooms.last if hall.long?) ].uniq.compact : []
        (rooms - staff).select { |room| room.capacity >= 2 }.sum(&:capacity)
      end

      def plan_gender(gender, halls_by_gender)
        youth = jovenes(gender)
        staff = @adults[gender]
        return if youth.empty? && staff.empty?

        halls = halls_by_gender[gender]
        halls = halls.partition { |hall| fixed_gender(hall) == gender }.flatten if @fixed_anchor&.any?
        halls += halls_by_gender[:spare].shift(1) while short?(halls, youth.size, staff.size) && halls_by_gender[:spare].any?
        halls_by_gender[gender] = halls
        active, staff_rooms, youth_rooms = choose_rooms(halls, youth.size, staff.size)

        spill = []
        missing = youth.size - youth_rooms.sum(&:capacity)
        if missing.positive?
          convertible = (staff_rooms - @hall_staff_rooms).reverse + (staff_rooms & @hall_staff_rooms).reverse
          spill, spill_staff = spill_rooms(gender, halls_by_gender, missing, staff.any? ? convertible : nil)
          spill_staff.each do |room|
            own = (staff_rooms - @hall_staff_rooms).last || staff_rooms.last
            staff_rooms.delete(own)
            youth_rooms << own if own && own.capacity >= 2
            staff_rooms << room
            @hall_staff_rooms << room
            @spill_staff << room
          end
          youth_rooms += spill
          missing = youth.size - youth_rooms.sum(&:capacity)
        end
        while missing.positive? && staff_rooms.size > 1
          room = staff_rooms.pop
          next if room.capacity < 2

          youth_rooms << room
          missing -= room.capacity
        end

        pour(youth, youth_rooms, gender, active, spill)
        fix_lone(gender)
        seat_adults(staff, staff_rooms, gender, active)
      end

      def short?(halls, youth, staff)
        _, staff_rooms, youth_rooms = choose_rooms(halls, youth, staff)
        youth_rooms.sum(&:capacity) < youth || (staff.positive? && staff_rooms.empty?)
      end

      def choose_rooms(halls, youth, staff)
        active = []
        capacity = 0
        halls.each do |hall|
          break if active.any? && capacity >= youth

          active << hall
          capacity += youth_capacity(hall)
        end
        loop do
          staff_rooms, youth_rooms = split_rooms(active, staff)
          return [ active, staff_rooms, youth_rooms ] if youth_rooms.sum(&:capacity) >= youth || active.size >= halls.size

          active << halls[active.size]
        end
      end

      def split_rooms(active, staff)
        free = active.to_h { |hall| [ hall, general_rooms(hall).reject { |room| taken?(room) } ] }
        with_staff = active.select { |hall| general_rooms(hall).size >= STAFF_ROOM_FROM }
        candidates = with_staff.filter_map { |hall| free[hall].first } +
                     with_staff.select(&:long?).filter_map { |hall| free[hall].last if free[hall].size > 2 }
        staff_rooms = candidates.first(staff)
        @hall_staff_rooms = staff_rooms.dup
        extra = active.flat_map { |hall| free[hall] }.reject { |room| staff_rooms.include?(room) }
        staff_rooms << extra.shift while staff_rooms.sum(&:capacity) < staff && extra.any?
        youth_rooms = active.flat_map { |hall| free[hall] }.reject { |room| staff_rooms.include?(room) || room.capacity < 2 }
        [ staff_rooms, youth_rooms ]
      end

      def spill_rooms(gender, halls_by_gender, missing, with_staff)
        youth = []
        staff = []
        convertible = with_staff&.dup
        halls_by_gender[(GENDERS - [ gender ]).first].reverse_each do |hall|
          break unless missing.positive?

          rooms = general_rooms(hall)
          first = rooms.size >= STAFF_ROOM_FROM ? rooms.first : nil
          movable = ->(room) { (slot = @slots[room.id]).nil? || (adult_slot?(slot) && slot.gender != gender) }
          block = rooms.reverse.take_while { |room| room != first && movable.(room) }
          taken = []
          credit = convertible&.first&.capacity.to_i
          credit = 0 if credit < 2
          need = missing - credit
          block.each do |room|
            break unless need.positive?
            next if room.capacity < 2

            taken << room
            need -= room.capacity
          end
          next if taken.empty?

          beside = nil
          if convertible
            beside = block[block.index(taken.last) + 1]
            beside ||= taken.pop if taken.size >= 2
            next if beside.nil?
          end
          used = taken + [ beside ].compact
          next unless relocate_out(hall, used, block)

          missing -= taken.sum(&:capacity)
          if beside
            missing -= credit
            convertible.shift
            staff << beside
          end
          youth.concat(taken)
        end
        [ youth, staff ]
      end

      def relocate_out(hall, used, block)
        moving = used.filter_map { |room| @slots[room.id] }
        return true if moving.empty?

        inner = used.map { |room| @room_order[room.id] }.min
        targets = general_rooms(hall).select { |room| @room_order[room.id] < inner && !taken?(room) && !used.include?(room) }
                                     .sort_by { |room| -@room_order[room.id] }
        pairs = moving.map { |slot| [ slot, targets.find { |room| room.capacity >= slot.occupants.size }.tap { |room| targets.delete(room) } ] }
        return false if pairs.any? { |_, room| room.nil? }

        pairs.each do |slot, room|
          @slots.delete(slot.room.id)
          slot.room = room
          @slots[room.id] = slot
        end
        true
      end

      def pour(youth, rooms, gender, active, spill)
        groups = youth.group_by(&:company_id)
        order = groups.keys.sort_by { |id| [ id ? 0 : 1, company_number(groups[id]) ] }
        order = shuffled(order)
        if @fixed_anchor&.any?
          order = order.each_with_index.sort_by { |id, index| [ @fixed_anchor[[ id, gender ]]&.first || Float::INFINITY, index ] }.map(&:first)
        end
        slack = rooms.sum(&:capacity) - youth.size
        unless rooms.empty?
          size = rooms.sum(&:capacity).fdiv(rooms.size)
          extra = [ @spare_rooms, 0 ].max
          slack = [ slack, ((youth.size.fdiv(size).ceil + extra) * size).floor - youth.size ].min
          @spare_rooms -= [ (rooms.size - youth.size.fdiv(size).ceil), extra ].min
        end
        index = 0
        current = nil

        order.each do |company_id|
          remaining = shuffled(groups[company_id])
          anchor = @fixed_anchor && @fixed_anchor[[ company_id, gender ]]
          if anchor && current.nil?
            position, hallway_id = anchor
            rooms = rooms.first(index) + rooms.drop(index).each_with_index
                                              .sort_by { |room, at| [ room.hallway_id == hallway_id ? 0 : 1, (@room_order[room.id] - position).abs, at ] }.map(&:first)
          end
          while remaining.any?
            if index >= rooms.size
              remaining.each { |person| leave_out(person) }
              remaining = []
              break
            end
            room = rooms[index]
            current ||= open_slot(room, :jovenes, gender, spill.include?(room))
            take = [ current.free, remaining.size ].min
            rooms_needed = remaining.size.fdiv(room.capacity).ceil
            if current.occupants.empty? && rooms_needed > 1 && slack >= rooms_needed * room.capacity - remaining.size
              take = remaining.size.fdiv(rooms_needed).ceil
            elsif remaining.size - take == 1 && take >= 2 && slack >= 1 && current.occupants.size + take - 1 >= 2
              take -= 1
            end
            current.occupants.concat(remaining.shift(take))

            if current.free.zero? || remaining.any?
              slack -= current.free
              index += 1
              current = nil
            elsif current.occupants.size >= 2 && slack >= current.free
              slack -= current.free
              index += 1
              current = nil
            end
          end
        end
      end

      def company_number(group)
        group.first.company&.number || 0
      end

      def open_slot(room, kind, gender, spill = false)
        hall = @hall_by_id[room.hallway_id]
        spill ||= @spill_staff.include?(room)
        @slots[room.id] = Slot.new(room: room, hallway: hall, kind: kind, gender: gender, occupants: [], spill: spill)
      end

      def fix_lone(gender)
        youth_slots = -> { @slots.values.select { |slot| slot.kind == :jovenes && slot.gender == gender } }
        youth_slots.call.select(&:lone?).each do |lone|
          next unless lone.lone?

          person = lone.occupants.first
          near = ->(slot) { [ slot.hallway == lone.hallway ? 0 : 1, slot.companies.include?(person.company_id) ? 0 : 1 ] }
          host = youth_slots.call.reject { |slot| slot.equal?(lone) || slot.free.zero? || slot.occupants.empty? }.min_by(&near)
          if host
            host.occupants << person
            @slots.delete(lone.room.id)
            next
          end

          donor = youth_slots.call.select { |slot| slot.occupants.size >= 3 }.min_by(&near)
          if donor
            moved = donor.occupants.find { |candidate| candidate.company_id == person.company_id } || donor.occupants.last
            donor.occupants.delete(moved)
            lone.occupants << moved
          end
        end
      end

      def seat_adults(staff, staff_rooms, gender, active)
        return if staff.empty?

        hall_counts = Hash.new { |hash, key| hash[key] = Hash.new(0) }
        @slots.each_value do |slot|
          next unless slot.kind == :jovenes && slot.gender == gender

          slot.occupants.each { |person| hall_counts[person.company_id][slot.hallway.id] += 1 }
        end
        affinity = ->(person, room) { person.company_id ? hall_counts[person.company_id][room.hallway_id] : 0 }

        counselors = shuffled(staff.select { |person| COUNSELOR_ROLES.include?(person.rol) })
        coordination = staff.select { |person| COORDINATION_ROLES.include?(person.rol) }.sort_by { |person| person.coordinador? ? 0 : 1 }
        logistics = shuffled(staff.select { |person| LOGISTICS_ROLES.include?(person.rol) })

        hall_rooms = staff_rooms & (@hall_staff_rooms || [])
        coordination_rooms = (staff_rooms - hall_rooms) + hall_rooms.reverse
        slots = staff_rooms.to_h { |room| [ room, open_slot(room, :consejeros, gender) ] }

        coordination_rooms.each do |room|
          break if coordination.empty?

          slots[room].kind = :coordinacion
          slots[room].occupants.concat(coordination.shift(room.capacity))
        end

        empty = slots.values.select { |slot| slot.occupants.empty? }
        counselors.product(empty).sort_by { |person, slot| -affinity.(person, slot.room) }.each do |person, slot|
          next if slot.occupants.any? || !counselors.include?(person)

          slot.occupants << person
          counselors.delete(person)
        end
        counselors.sort_by { |person| -(slots.values.map { |slot| affinity.(person, slot.room) }.max || 0) }.each do |person|
          slot = slots.values.select { |candidate| candidate.free.positive? }.max_by { |candidate| [ affinity.(person, candidate.room), -@room_order[candidate.room.id] ] }
          slot ? slot.occupants << person : (@waiting_adults[gender] << person)
        end

        rest = coordination + logistics
        slots.values.sort_by { |slot| [ slot.kind == :coordinacion ? 1 : 0, @room_order[slot.room.id] ] }.each do |slot|
          slot.occupants.concat(rest.shift(slot.free))
        end
        @waiting_adults[gender].concat(rest)
        slots.each_value { |slot| @slots.delete(slot.room.id) if slot.occupants.empty? }
      end

      def plan_couples
        COUPLES.each do |purpose, rol|
          people = @people.select { |person| person.rol == rol }
          next if people.empty?

          rooms = @hallways.flat_map(&:rooms).reject { |room| taken?(room) }
          room = rooms.select { |candidate| candidate.purpose == purpose.to_s && candidate.capacity >= people.size }.min_by { |candidate| @room_order[candidate.id] } ||
                 rooms.select { |candidate| candidate.purpose_auto? && candidate.capacity >= people.size }
                      .min_by { |candidate| [ candidate.capacity, -@room_order[candidate.id] ] }
          label = purpose == :direccion ? "el matrimonio director" : "el matrimonio de logística"
          if room
            open_slot(room, purpose, nil).occupants.concat(people)
          else
            @warnings << "No quedó cuarto para #{label}: apártale uno en la configuración del hotel."
            people.each { |person| @unplaced << [ person, "Sin cuarto para #{label}" ] }
          end
        end
      end

      def seat_marked
        @waiting_adults = Hash.new { |hash, key| hash[key] = [] }
        { coordinacion: COORDINATION_ROLES, comite_logistica: LOGISTICS_ROLES }.each do |purpose, roles|
          groups = GENDERS.index_with do |gender|
            @adults[gender].select { |person| roles.include?(person.rol) }.sort_by { |person| person.coordinador? ? 0 : 1 }
          end
          @hallways.flat_map(&:rooms).select { |room| room.purpose == purpose.to_s && !taken?(room) }
                   .sort_by { |room| @room_order[room.id] }.each do |room|
            break if groups.values.all?(&:empty?)

            gender = GENDERS.max_by { |candidate| [ [ groups[candidate].size, room.capacity ].min, candidate == "M" ? 1 : 0 ] }
            seated = groups[gender].shift(room.capacity)
            open_slot(room, purpose, gender).occupants.concat(seated)
            @adults[gender] -= seated
          end
        end
      end

      def seat_leftover_adults(gender, halls_by_gender)
        waiting = @waiting_adults[gender]
        return if waiting.empty?

        @slots.values.select { |slot| adult_slot?(slot) && slot.gender == gender && slot.free.positive? }
              .sort_by { |slot| @room_order[slot.room.id] }
              .each { |slot| slot.occupants.concat(waiting.shift(slot.free)) }

        own = halls_by_gender[gender].map(&:id)
        spare = halls_by_gender[:spare].map(&:id)
        free = @hallways.flat_map(&:rooms).select { |room| room.purpose_auto? && !taken?(room) }
                        .sort_by { |room| own.include?(room.hallway_id) ? [ 0, @room_order[room.id] ] : (spare.include?(room.hallway_id) ? [ 1, @room_order[room.id] ] : [ 2, -@room_order[room.id] ]) }
        free.each do |room|
          break if waiting.empty?

          other = !own.include?(room.hallway_id) && !spare.include?(room.hallway_id)
          slot = open_slot(room, :consejeros, gender, other)
          slot.occupants.concat(waiting.shift(room.capacity))
          push_to_end(slot) if other
        end
        return if waiting.empty?

        waiting.each { |person| leave_out(person) }
        waiting.clear
      end

      def group_word(person)
        return "jóvenes (#{gender_word(person.gender)})" if person.joven?

        LOGISTICS_ROLES.include?(person.rol) ? "logística (#{gender_word(person.gender)})" : gender_word(person.gender, staff: true)
      end

      def leave_out(person)
        @unplaced << [ person, "No quedan camas para #{group_word(person)}" ]
      end

      def use_every_bed
        waiting, @unplaced = @unplaced.partition { |person, _| person.joven? || ADULT_ROLES.include?(person.rol) }
        waiting = waiting.map(&:first)
        [ false, true ].each { |reserved_too| waiting = settle(waiting, reserved_too) if waiting.any? }
        waiting.each { |person| leave_out(person) }
      end

      def group_of(person) = [ person.joven? ? :joven : :adulto, person.gender ]

      def slot_group(slot)
        [ slot.kind == :jovenes ? :joven : :adulto, slot.gender ] if slot.kind == :jovenes || adult_slot?(slot)
      end

      def settle(waiting, reserved_too)
        slots = @slots.values.select { |slot| slot_group(slot) }
        everyone = slots.flat_map(&:occupants) + waiting
        beds = slots.group_by { |slot| slot_group(slot) }.transform_values { |own| own.sum { |slot| [ slot.room.capacity, slot.occupants.size ].max } }
        fixed_ids = slots.select(&:fixed).flat_map(&:occupants).map(&:id).to_set
        logistics = everyone.select { |person| LOGISTICS_ROLES.include?(person.rol) && !fixed_ids.include?(person.id) }.map(&:gender).tally
        usable = ->(room) { room.purpose_auto? || (reserved_too && (room.purpose_comite_logistica? || room.purpose_coordinacion?)) }
        rooms = @hallways.flat_map(&:rooms).select { |room| usable.(room) && (@slots[room.id].nil? || (slot_group(@slots[room.id]) && !@slots[room.id].fixed)) }
        held = rooms.group_by { |room| [ @slots[room.id] && slot_group(@slots[room.id]), room.capacity ] }

        changes = RoomPlanner::BedBalancer.new(people: everyone.map { |person| group_of(person) }.tally, logistics: logistics,
                                               beds: beds, rooms: held.transform_values(&:size)).call
        opened = changes.map do |from, capacity, to|
          room = held[[ from, capacity ]].min_by { |candidate| handover_order(candidate, to) }
          held[[ from, capacity ]].delete(room)
          [ room, to ]
        end
        waiting += opened.flat_map { |room, _| @slots.delete(room.id)&.occupants.to_a }
        opened.each do |room, (type, gender)|
          open_slot(room, type == :joven ? :jovenes : :consejeros, gender, other_gender_hallway?(room, gender))
          @warnings << "El cuarto #{room.number} estaba apartado (#{room.purpose_label}), pero faltaban camas y se usó para otras personas." unless room.purpose_auto?
        end
        GENDERS.flat_map { |gender| seat_waiting_jovenes(waiting, gender) + seat_waiting_adults(waiting, gender) }
               .tap { @slots.delete_if { |_, slot| slot.occupants.empty? } }
      end

      def other_gender_hallway?(room, gender)
        @halls_by_gender[(GENDERS - [ gender ]).first].any? { |hall| hall.id == room.hallway_id }
      end

      def handover_order(room, group)
        gender = group.last
        neighbours = general_rooms(@hall_by_id[room.hallway_id])
        at = neighbours.index(room)
        beside = at && [ (neighbours[at - 1] if at.positive?), neighbours[at + 1] ].compact.any? { |other| @slots[other.id]&.gender == gender }
        [ other_gender_hallway?(room, gender) ? 1 : 0, @hall_staff_rooms.to_a.include?(room) ? 1 : 0, beside ? 0 : 1,
          @slots[room.id]&.occupants.to_a.size, -@room_order[room.id] ]
      end

      def seat_waiting_jovenes(waiting, gender)
        left = waiting.select { |person| person.joven? && person.gender == gender }.group_by(&:company_id).values.flatten
        return left if left.empty?

        slots = @slots.values.select { |slot| slot.kind == :jovenes && slot.gender == gender }
        left = left.reject do |person|
          slot = slots.select { |candidate| candidate.free.positive? }.min_by do |candidate|
            [ candidate.companies.include?(person.company_id) ? 0 : 1, candidate.occupants.empty? ? 1 : 0, @room_order[candidate.room.id] ]
          end
          slot && slot.occupants << person
        end
        @slots.delete_if { |_, slot| slot.kind == :jovenes && slot.gender == gender && slot.occupants.empty? }
        fix_lone(gender)
        left
      end

      def seat_waiting_adults(waiting, gender)
        left = waiting.select { |person| !person.joven? && person.gender == gender }
        return left if left.empty?

        logistics, others = left.partition { |person| LOGISTICS_ROLES.include?(person.rol) }
        slots = @slots.values.select { |slot| adult_slot?(slot) && slot.gender == gender }.sort_by { |slot| [ slot.occupants.empty? ? 1 : 0, @room_order[slot.room.id] ] }
        slots.each { |slot| slot.occupants.concat(others.shift([ slot.free, 0 ].max)) }
        slots.reject(&:fixed).each do |slot|
          slot.occupants.select { |person| LOGISTICS_ROLES.include?(person.rol) }.first(others.size).each do |person|
            slot.occupants[slot.occupants.index(person)] = others.shift
            logistics << person
          end
        end
        slots.each { |slot| slot.occupants.concat(logistics.shift([ slot.free, 0 ].max)) }
        others + logistics
      end

      def warn_hallways_without_staff
        @slots.values.group_by(&:hallway).each do |hall, slots|
          next if general_rooms(hall).size < STAFF_ROOM_FROM || slots.any? { |slot| slot.kind != :jovenes }

          gender = slots.map(&:gender).tally.max_by(&:last).first
          @warnings << "El pasillo #{hall.name} no tiene cuarto de #{gender == "M" ? "consejeras" : "consejeros"}: no alcanzan para todos los pasillos."
        end
      end

      def warn_lone
        @slots.each_value.select(&:lone?).each do |slot|
          @warnings << "#{slot.occupants.first.full_name} quedaría solo en el cuarto #{slot.room.number}: acomódalo a mano."
        end
      end

      def warn_missing_beds
        missing = @unplaced.map(&:first).select { |person| person.joven? || ADULT_ROLES.include?(person.rol) }
        missing.group_by { |person| group_word(person) }.each do |who, people|
          @warnings << "#{people.one? ? "Falta 1 cama" : "Faltan #{people.size} camas"} para #{who}: agrega cuartos o camas en la configuración del hotel."
        end
        return if missing.none?(&:joven?) || @fixed.values.flatten.none? { |person| LOGISTICS_ROLES.include?(person.rol) }

        @warnings << "Hay jóvenes sin cama y logística conserva sus cuartos: con «Reordenar al staff» los jóvenes van primero."
      end

      def push_to_end(slot)
        rooms = general_rooms(slot.hallway)
        loop do
          following = rooms[rooms.index(slot.room) + 1] or break
          host = @slots[following.id]
          break unless host && adult_slot?(host) && host.gender != slot.gender && following.capacity == slot.room.capacity

          here = slot.room
          host.room = here
          slot.room = following
          @slots[here.id] = host
          @slots[following.id] = slot
        end
      end

      def label_adult_rooms
        @slots.each_value do |slot|
          next unless adult_slot?(slot)

          roles = slot.occupants.map(&:rol).uniq
          slot.kind = if roles == [ "consejero" ] then :consejeros
          elsif (roles - COORDINATION_ROLES).empty? then :coordinacion
          elsif (roles - LOGISTICS_ROLES).empty? then :comite_logistica
          else :staff
          end
        end
      end

      def index_people
        @where = {}
        @slots.each_value { |slot| slot.occupants.each { |person| @where[person.id] = slot } }
        @rules_of = Hash.new { |hash, key| hash[key] = [] }
        @rules.each { |rule| [ rule.a, rule.b ].each { |id| @rules_of[id] << rule } }
      end

      def enforce_rules
        return if @rules.empty?

        index_people
        2.times { @rules.each { |rule| repair(rule) unless rule_met?(rule) } }
        @broken_rules = @rules.reject { |rule| rule_met?(rule) }.map(&:number)
      end

      def rule_met?(rule)
        first, second = @where[rule.a], @where[rule.b]
        return true if first.nil? || second.nil?

        case rule.kind
        when "separados" then !first.equal?(second)
        when "juntos" then first.equal?(second)
        when "cerca" then near_slots?(first, second)
        end
      end

      def near_slots?(first, second)
        return true if first.equal?(second)

        map = HotelMap.current
        a, b = map.room(first.room.number), map.room(second.room.number)
        return Math.hypot(a.x - b.x, a.y - b.y) <= RoomRule::NEAR_DISTANCE if a && b

        first.hallway == second.hallway && (@room_order[first.room.id] - @room_order[second.room.id]).abs <= RoomRule::NEAR_IN_HALLWAY
      end

      def room_class(slot)
        return if slot.fixed
        return :jovenes if slot.kind == :jovenes

        :adultos if adult_slot?(slot)
      end

      def peers_of(slot)
        @slots.values.select { |other| !other.equal?(slot) && other.gender == slot.gender && room_class(other) == room_class(slot) }
      end

      def repair(rule)
        a, b = @people_by_id.values_at(rule.a, rule.b)
        return if a.nil? || b.nil? || @where[a.id].nil? || @where[b.id].nil?

        case rule.kind
        when "separados" then [ b, a ].any? { |mover| move_to_any(mover, peers_of(@where[mover.id])) }
        when "juntos" then [ [ b, a ], [ a, b ] ].any? { |mover, anchor| move_to_any(mover, [ @where[anchor.id] ], keep: anchor) }
        when "cerca"
          [ [ b, a ], [ a, b ] ].any? do |mover, anchor|
            targets = peers_of(@where[mover.id]).select { |slot| near_slots?(slot, @where[anchor.id]) }
            move_to_any(mover, targets.sort_by { |slot| (@room_order[slot.room.id] - @room_order[@where[anchor.id].room.id]).abs })
          end
        end
      end

      def move_to_any(mover, targets, keep: nil)
        from = @where[mover.id]
        return false if from.nil? || room_class(from).nil?

        targets.select { |slot| room_class(slot) == room_class(from) && slot.gender == from.gender }.each do |target|
          return true if target.free.positive? && try_moves({ mover => target })

          partners = target.occupants.reject { |person| person.equal?(keep) || person.equal?(mover) }
          partners.sort_by { |person| person.company_id == mover.company_id ? 0 : 1 }.each do |partner|
            return true if try_moves({ mover => target, partner => from })
          end
        end
        false
      end

      def try_moves(moves, weigh: false)
        touched = moves.keys.flat_map { |person| @rules_of[person.id] }.uniq
        before = touched.select { |rule| rule_met?(rule) }
        origins = moves.keys.to_h { |person| [ person, @where[person.id] ] }
        affected = (origins.values + moves.values).uniq
        cost_before = local_cost(affected) if weigh
        place = ->(plan) { plan.each { |person, slot| @where[person.id].occupants.delete(person); slot.occupants << person; @where[person.id] = slot } }
        place.(moves)

        broken = before.any? { |rule| !rule_met?(rule) }
        unfit = affected.any? { |slot| slot.lone? || slot.free.negative? }
        worse = weigh && !broken && !unfit && local_cost(affected) >= cost_before
        return true unless broken || unfit || worse

        place.(origins)
        false
      end

      def enforce_conditions
        return unless @evaluator

        index_people
        @evaluator.prepare(@slots.values)
        ordered = @evaluator.conditions.sort_by { |condition| [ condition.obligatoria? ? 0 : 1, condition.number ] }
        2.times do
          ordered.each do |condition|
            offenders(condition).each { |person| relocate(person, condition) if offending?(person, condition) }
          end
        end
      end

      def conditions_cost
        return 0 unless @evaluator

        @evaluator.prepare(@slots.values)
        halls = @slots.values.map(&:hallway).uniq
        @evaluator.cost(@slots.values, hallway_groups: @evaluator.hallway_wide? ? halls.map { |hall| hallway_occupants(hall) } : [])
      end

      def hallway_wide?(condition) = condition.roles? && condition.scope == "pasillo"

      def hallway_occupants(hall) = @slots.each_value.select { |slot| slot.hallway == hall }.flat_map(&:occupants)

      def offenders(condition)
        if hallway_wide?(condition)
          @slots.values.map(&:hallway).uniq.flat_map { |hall| @evaluator.misses_in(condition, hallway_occupants(hall), nil) }
        else
          @slots.values.flat_map { |slot| @evaluator.misses_in(condition, slot.occupants, slot) }
        end.uniq
      end

      def offending?(person, condition)
        slot = @where[person.id]
        return false unless slot

        occupants = hallway_wide?(condition) ? hallway_occupants(slot.hallway) : slot.occupants
        @evaluator.misses_in(condition, occupants, slot).include?(person)
      end

      def relocate(person, condition)
        from = @where[person.id]
        return if room_class(from).nil?

        targets = peers_of(from)
        targets += empty_slots_for(from) if room_class(from) == :adultos
        targets = targets.select { |slot| @evaluator.place_ok?(condition, slot) != condition.negated? } if condition.lugar?
        # A preference never outweighs a mixed room, so only rooms of their own company are worth trying.
        keep_company = condition.preferencia? && from.kind == :jovenes && !from.mixed?
        targets = targets.select { |slot| slot.mixed? || slot.companies == [ person.company_id ] } if keep_company
        targets.sort_by { |slot| [ slot.occupants.empty? ? 1 : 0, (@room_order[slot.room.id] - @room_order[from.room.id]).abs, @room_order[slot.room.id] ] }
               .first(CONDITION_TARGETS).each do |target|
          if target.occupants.empty?
            @slots[target.room.id] = target
            return if try_moves({ person => target }, weigh: true)

            @slots.delete(target.room.id)
            next
          end
          return if target.free.positive? && try_moves({ person => target }, weigh: true)

          partners = target.occupants.sort_by { |other| other.company_id == person.company_id ? 0 : 1 }
          partners = partners.select { |other| other.company_id == person.company_id } if keep_company
          partners.each do |partner|
            return if try_moves({ person => target, partner => from }, weigh: true)
          end
        end
      end

      def empty_slots_for(from)
        halls = @slots.each_value.select { |slot| slot.gender == from.gender && !slot.spill }.map(&:hallway).uniq
        halls.flat_map { |hall| general_rooms(hall).reject { |room| taken?(room) } }
             .map { |room| Slot.new(room: room, hallway: @hall_by_id.fetch(room.hallway_id), kind: from.kind, gender: from.gender, occupants: []) }
      end

      def local_cost(slots)
        groups = @evaluator.hallway_wide? ? slots.map(&:hallway).uniq.map { |hall| hallway_occupants(hall) } : []
        @evaluator.cost(slots, hallway_groups: groups) + slots.count(&:mixed?) * MIXED_ROOM_COST
      end
  end
end
