class RoomPlanner
  TRIALS = 12
  STAFF_ROOM_FROM = 3
  GENDERS = %w[M H].freeze
  COUNSELOR_ROLES = %w[consejero].freeze
  COORDINATION_ROLES = %w[coordinador auxiliar consejero_asistente].freeze
  LOGISTICS_ROLES = %w[logistica].freeze
  ADULT_ROLES = (COUNSELOR_ROLES + COORDINATION_ROLES + LOGISTICS_ROLES).freeze
  STAFF_ORDER = [ COUNSELOR_ROLES, COORDINATION_ROLES, LOGISTICS_ROLES ].freeze
  COUPLES = { direccion: "director", logistica: "director_logistica" }.freeze
  PLANNED_ROLES = Participant.rols.keys.freeze
  UNPLACED_JOVEN_COST = 100_000_000
  UNPLACED_STAFF_COST = 1_000_000
  UNPLACED_LOGISTICS_COST = 10_000
  CONDITION_TARGETS = 40
  REPAIRED_TRIALS = 3
  MIXED_ROOM_COST = 10
  LONE_MEMBER_COST = 20
  PAIR_COST = 40
  OTHER_HALLWAY_STEPS = 100

  Stretch = Struct.new(:hallway, :rooms, :whole, :guest) do
    def long? = whole && hallway.long?
    def at_start? = rooms.first == hallway.rooms.find { |room| room.purpose_auto? }
    def for_staff(free)
      return [] if rooms.size < (guest ? 2 : STAFF_ROOM_FROM)

      guest && at_start? ? free.last(1) : free.first(1)
    end
  end

  Rule = Struct.new(:number, :kind, :a, :b)

  Slot = Struct.new(:room, :hallway, :kind, :gender, :occupants, :spill, :fixed, keyword_init: true) do
    def free = room.capacity - occupants.size
    def companies = occupants.map(&:company_id).uniq
    def mixed? = kind == :jovenes && companies.size > 1
    def lone? = kind == :jovenes && occupants.size == 1
    def pair? = kind == :jovenes && occupants.size == 2
    def lone_members = mixed? ? occupants.map(&:company_id).tally.values.count(1) : 0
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
        slot.occupants.each { |person| map[person.id] = slot.room.number unless person.held_bed }
      end
    end

    def slot_for(room) = slots[room.id]
    def placed_count = assignments.size
    def rooms_used = slots.size
    def mixed_rooms = slots.values.count(&:mixed?)
    def lone_rooms = slots.values.count(&:lone?)
    def pair_rooms = slots.values.count(&:pair?)
    def lone_members = slots.values.sum(&:lone_members)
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
      @score ||= [ unplaced.sum { |person, _| unplaced_cost(person) }, broken_rules.size, lone_rooms, condition_cost / RoomConditionEvaluator::OBLIGATORY_COST,
                   spill_rooms, split_companies, pair_rooms, lone_members, mixed_rooms, condition_cost, rooms_used ]
    end

    private
      def unplaced_cost(person)
        return UNPLACED_JOVEN_COST if person.joven?

        LOGISTICS_ROLES.include?(person.rol) ? UNPLACED_LOGISTICS_COST : UNPLACED_STAFF_COST
      end
  end

  def self.people(arrived_only: false)
    jovenes = Participant.joven.coming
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
    holds = BedHold.order(:id).pluck(:id, :room_id, :gender)
    rules = RoomRule.order(:number).pluck(:number, :kind, :participant_id, :other_id)
    conditions = RoomCondition.enabled.order(:number).pluck(:number, :updated_at)
    Digest::SHA256.hexdigest([ people, rooms, halls, holds, rules, conditions ].to_json)[0, 16]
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
    @fixed = @fixed.merge(BedHold.stand_ins(@hallways.flat_map(&:rooms))) { |_, people, holds| people + holds }
    @rules = (rules || RoomRule.for_planning(@people.map(&:id))).map do |rule|
      rule.is_a?(Rule) ? rule : Rule.new(rule.number, rule.kind, rule.participant_id, rule.other_id)
    end
    conditions ||= RoomCondition.enabled.ordered.to_a
    @evaluator = RoomConditionEvaluator.new(conditions: conditions, planned_ids: @people.map(&:id), hallways: @hallways) if conditions.any?
  end

  def call
    random = Random.new(@seed || 0)
    zones = {}
    attempts = Array.new(TRIALS) do |index|
      Attempt.new(hallways: @hallways, people: @people, random: Random.new(random.rand(2**31)),
                  shuffle: !(@seed.nil? && index.zero?), rules: @rules, fixed: @fixed, evaluator: @evaluator, zones: zones).run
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
    def initialize(hallways:, people:, random:, shuffle:, rules: [], fixed: {}, evaluator: nil, zones: {})
      @zones = zones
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
      @unplaced = []
      @warnings = []
      @rules = rules
      @broken_rules = []
    end

    def run
      seat_fixed
      plan_couples
      @waiting_adults = Hash.new { |hash, key| hash[key] = [] }
      assign_zones
      seat_marked
      GENDERS.each { |gender| plan_gender(gender) }
      GENDERS.each { |gender| seat_leftover_adults(gender) }
      self
    end

    def complete? = @unplaced.empty?

    def missing_cost = Plan.new(seed: nil, slots: @slots, unplaced: @unplaced, warnings: [], arrived_only: false).score

    def finish
      use_every_bed
      staff_borders
      bring_counselors_near
      warn_hallways_without_staff
      warn_lone
      warn_missing_beds
      warn_released_rooms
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

      def general_rooms(hall) = (@general_rooms ||= {})[hall.id] ||= hall.rooms.select { |room| room.purpose_auto? || @zone.released.include?(room.id) }

      def stretch_rooms(gender) = @stretches[gender].flat_map(&:rooms)

      def shuffled(list)
        @shuffle ? list.shuffle(random: @random) : list
      end

      def assign_zones
        needs = GENDERS.index_with do |gender|
          groups = { coordination: COORDINATION_ROLES, logistics: LOGISTICS_ROLES, counselors: COUNSELOR_ROLES }
          groups.transform_values { |roles| @adults[gender].count { |person| roles.include?(person.rol) } }.merge(jovenes: jovenes(gender).size, roomy: roomy_beds(gender))
        end
        fixed = @slots.values.select { |slot| slot.fixed && slot.gender }.to_h { |slot| [ slot.room.id, [ slot.gender, [ slot.free, 0 ].max ] ] }
        @zone = @zones[:found] ||= Zones.new(hallways: @hallways, taken: @slots.keys.to_set, fixed: fixed, needs: needs).call
        @stretches = GENDERS.index_with { [] }
        @hallways.each do |hall|
          own = general_rooms(hall).group_by { |room| @zone.genders[room.id] }.except(nil)
          guest = if own.size > 1 then hall.gender ? own.keys.find { |gender| gender != hall.gender } : own.min_by { |_, rooms| rooms.size }.first end
          own.each { |gender, rooms| @stretches[gender] << Stretch.new(hall, rooms, own.one?, gender == guest) }
        end
        @spill_rooms = @stretches.values.flatten(1).select(&:guest).flat_map(&:rooms).map(&:id).to_set
      end

      def roomy_beds(gender)
        rooms = @hallways.flat_map(&:rooms).select(&:purpose_auto?)
        size = rooms.any? ? rooms.sum(&:capacity).fdiv(rooms.size) : 1
        jovenes(gender).group_by(&:company_id).values.sum { |group| group.size.fdiv(size).ceil * size }
      end

      def seat_fixed
        @fixed.each do |room_id, people|
          room = @hallways.flat_map(&:rooms).find { |candidate| candidate.id == room_id }
          kind = COUPLES.find { |_, rol| people.all? { |person| person.rol == rol } }&.first || :staff
          gender = kind == :staff ? people.filter_map(&:gender).tally.max_by(&:last)&.first : nil
          open_slot(room, kind, gender).tap { |slot| slot.fixed = true }.occupants.concat(people)
        end
        @fixed_anchor = @fixed.values.flatten.select { |person| COUNSELOR_ROLES.include?(person.rol) && person.company_id }
                              .each_with_object({}) do |person, map|
          room = @slots.values.find { |slot| slot.occupants.include?(person) }.room
          key = [ person.company_id, person.gender ]
          map[key] = [ map[key], [ @room_order[room.id], room.hallway_id ] ].compact.min
        end
      end

      def plan_gender(gender)
        youth = jovenes(gender)
        staff = @adults[gender]
        return if youth.empty? && staff.empty?

        @stretches[gender] = without_guests(gender, youth.size)
        staff_rooms, youth_rooms = choose_rooms(@stretches[gender].partition { |hall| !hall.guest }.flatten(1), youth, staff.size)
        missing = youth.size - youth_rooms.sum(&:capacity)
        while missing.positive? && staff_rooms.size > 1
          room = staff_rooms.pop
          next if room.capacity < 2

          youth_rooms << room
          missing -= room.capacity
        end

        pour(youth, youth_rooms, gender)
        fix_lone(gender)
        seat_adults(staff, beside_jovenes(staff_rooms, staff.size, gender), gender)
      end

      def beside_jovenes(staff_rooms, staff, gender)
        halls = @slots.values.select { |slot| slot.kind == :jovenes && slot.gender == gender }.map(&:hallway).uniq
        near, astray = staff_rooms.partition { |room| halls.include?(@hall_by_id[room.hallway_id]) }
        return staff_rooms if halls.empty? || astray.empty?

        idle = @stretches[gender].reject(&:guest).select { |hall| halls.include?(hall.hallway) }.flat_map(&:rooms).reject { |room| taken?(room) || near.include?(room) }
        near << idle.shift while near.sum(&:capacity) < staff && idle.any?
        near << astray.shift while near.sum(&:capacity) < staff && astray.any?
        near
      end

      def without_guests(gender, youth)
        halls = @stretches[gender]
        own = halls.reject(&:guest)
        return halls if own.size == halls.size

        missing = [ halls, own ].map do |some|
          BedSplit.new(jovenes: youth, adults: @adults[gender].size, logistics: @adults[gender].count { |person| LOGISTICS_ROLES.include?(person.rol) },
                       locked: @slots.values.sum { |slot| adult_slot?(slot) && slot.gender == gender ? [ slot.free, 0 ].max : 0 },
                       capacities: some.flat_map(&:rooms).reject { |room| taken?(room) }.map(&:capacity).tally).missing
        end
        missing.uniq.one? ? own : halls
      end

      def choose_rooms(halls, youth, staff)
        size = halls.flat_map(&:rooms).then { |rooms| rooms.any? ? rooms.sum(&:capacity).fdiv(rooms.size) : 1 }
        wanted = youth.group_by(&:company_id).values.sum { |group| group.size.fdiv(size).ceil }
        own = halls.count { |hall| !hall.guest }
        active = @fixed_anchor.any? ? own : 1
        loop do
          staff_rooms, youth_rooms = split_rooms(halls.first(active), staff)
          fits = youth_rooms.sum(&:capacity) >= youth.size && (youth_rooms.size >= wanted || active >= own)
          return [ staff_rooms, youth_rooms ] if fits || active >= halls.size

          active += 1
        end
      end

      def split_rooms(active, staff)
        free = active.to_h { |hall| [ hall, hall.rooms.reject { |room| taken?(room) } ] }
        candidates = active.sort_by.with_index { |hall, index| [ hall.guest ? 0 : 1, index ] }.flat_map { |hall| hall.for_staff(free[hall]) } +
                     active.select { |hall| hall.long? && hall.rooms.size >= STAFF_ROOM_FROM }.filter_map { |hall| free[hall].last if free[hall].size > 2 }
        staff_rooms = candidates.first(staff)
        (@hall_staff_rooms ||= []).concat(staff_rooms)
        while staff_rooms.sum(&:capacity) < staff && (room = next_staff_room(free, staff_rooms))
          staff_rooms << room
        end
        youth_rooms = active.flat_map { |hall| free[hall] }.reject { |room| staff_rooms.include?(room) || room.capacity < 2 }
        [ staff_rooms, youth_rooms ]
      end

      def next_staff_room(free, staff_rooms)
        open = free.reject { |_, rooms| (rooms - staff_rooms).empty? }
        hall, rooms = open.min_by.with_index { |(hall, rooms), index| [ hall.guest ? 1 : 0, (rooms & staff_rooms).size.fdiv(rooms.size), index ] }
        hall && (rooms - staff_rooms).then { |left| (rooms & staff_rooms).include?(rooms.last) ? left.first : left.last }
      end

      def pour(youth, rooms, gender)
        groups = youth.group_by(&:company_id)
        order = shuffled(groups.keys.sort_by { |id| [ id ? 0 : 1, company_number(groups[id]) ] })
        order = order.each_with_index.sort_by { |id, index| [ @fixed_anchor[[ id, gender ]]&.first || Float::INFINITY, index ] }.map(&:first)
        list = order.flat_map { |id| shuffled(groups[id]) }
        list.pop([ list.size - rooms.sum(&:capacity), 0 ].max).each { |person| leave_out(person) }
        return if list.empty?

        guests, own = rooms.partition { |room| @spill_rooms.include?(room.id) }
        rooms = own.sort_by { |room| @room_order[room.id] } + guests.sort_by { |room| @room_order[room.id] }
        homes = order.to_h { |id| [ id, @fixed_anchor[[ id, gender ]]&.last ] }.compact
        seats = YouthSeating.new(groups: list.group_by(&:company_id).values, rooms: rooms, positions: @room_order, homes: homes, random: @random).call
        idle = own - seats.map(&:first)
        seats.each { |room, people| open_slot(idle_room(room, people, idle), :jovenes, gender).occupants.concat(people) }
      end

      def idle_room(room, people, idle)
        return room unless @spill_rooms.include?(room.id)

        idle.select { |candidate| candidate.capacity >= people.size }.min_by(&:capacity).tap { |found| idle.delete(found) } || room
      end

      def company_number(group)
        group.first.company&.number || 0
      end

      def open_slot(room, kind, gender)
        @slots[room.id] = Slot.new(room: room, hallway: @hall_by_id[room.hallway_id], kind: kind, gender: gender, occupants: [],
                                   spill: @spill_rooms&.include?(room.id) || false)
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

      def seat_adults(staff, staff_rooms, gender)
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
        { coordinacion: COORDINATION_ROLES, comite_logistica: LOGISTICS_ROLES }.each do |purpose, roles|
          GENDERS.each do |gender|
            group = @adults[gender].select { |person| roles.include?(person.rol) }.sort_by { |person| person.coordinador? ? 0 : 1 }
            @hallways.flat_map(&:rooms).each do |room|
              break if group.empty?
              next if room.purpose != purpose.to_s || taken?(room) || @zone.released.include?(room.id) || @zone.genders[room.id] != gender

              seated = group.shift(room.capacity)
              open_slot(room, purpose, gender).occupants.concat(seated)
              @adults[gender] -= seated
            end
          end
        end
      end

      def seat_leftover_adults(gender)
        waiting = @waiting_adults[gender]
        return if waiting.empty?

        @slots.values.select { |slot| adult_slot?(slot) && slot.gender == gender && slot.free.positive? }
              .sort_by { |slot| @room_order[slot.room.id] }
              .each { |slot| slot.occupants.concat(waiting.shift(slot.free)) }

        stretch_rooms(gender).each do |room|
          break if waiting.empty?

          open_slot(room, :consejeros, gender).occupants.concat(waiting.shift(room.capacity)) unless taken?(room)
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
        GENDERS.each do |gender|
          own = waiting.map(&:first).select { |person| person.gender == gender }
          settle(own, gender).each { |person| leave_out(person) } if own.any?
        end
      end

      def settle(waiting, gender)
        slots = @slots.values.select { |slot| slot.gender == gender && (slot.kind == :jovenes || adult_slot?(slot)) }
        rooms = stretch_rooms(gender).select { |room| @slots[room.id].nil? || (slots.include?(@slots[room.id]) && !@slots[room.id].fixed) }
        locked = slots.reject { |slot| rooms.include?(slot.room) }
        jovenes, adults = (slots.flat_map(&:occupants) + waiting).partition(&:joven?)
        logistics = (adults - locked.select(&:fixed).flat_map(&:occupants)).count { |person| LOGISTICS_ROLES.include?(person.rol) }
        for_adults = rooms.select { |room| @slots[room.id] && adult_slot?(@slots[room.id]) }
        split = BedSplit.new(jovenes: jovenes.size, adults: adults.size, logistics: logistics, capacities: rooms.map(&:capacity).tally,
                             locked: locked.sum { |slot| [ slot.room.capacity, slot.occupants.size ].max })
        current = for_adults.map(&:capacity).tally
        split.adult_rooms(current).each do |capacity, count|
          change = count - current.fetch(capacity, 0)
          candidates = rooms.select { |room| room.capacity == capacity && for_adults.include?(room) == change.negative? }
          candidates.sort_by { |room| handover_order(room) }.first(change.abs).each do |room|
            waiting += @slots.delete(room.id)&.occupants.to_a
            open_slot(room, change.positive? ? :consejeros : :jovenes, gender)
          end
        end
        rooms.each { |room| open_slot(room, room.capacity < 2 ? :consejeros : :jovenes, gender) unless taken?(room) }
        (seat_waiting_jovenes(waiting, gender) + seat_waiting_adults(waiting, gender)).tap { @slots.delete_if { |_, slot| slot.occupants.empty? } }
      end

      def handover_order(room)
        [ @hall_staff_rooms.to_a.include?(room) ? 1 : 0, @slots[room.id]&.occupants.to_a.size, -@room_order[room.id] ]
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

      def staff_borders
        @border_rooms = Set.new
        borders.each do |hall, pair|
          slot = pair.select { |side| adult_slot?(side) }.min_by { |side| staff_rank(side) } || bring_staff(pair)
          if slot
            @border_rooms << slot.room.id
            bring_better_staff(slot)
          else
            @warnings << "El pasillo #{hall.name} es mixto y no quedó un cuarto de staff entre las mujeres y los hombres: acomódalo a mano."
          end
        end
      end

      def borders
        @slots.values.select(&:gender).group_by(&:hallway).flat_map do |hall, slots|
          slots.sort_by { |slot| @room_order[slot.room.id] }.each_cons(2).reject { |one, other| one.gender == other.gender }.map { |pair| [ hall, pair ] }
        end
      end

      def staff_rank(slot) = slot.occupants.map { |person| staff_order(person) }.min || STAFF_ORDER.size

      def staff_order(person) = STAFF_ORDER.index { |roles| roles.include?(person.rol) } || STAFF_ORDER.size

      def movable_staff(gender)
        @slots.values.select do |slot|
          slot.gender == gender && adult_slot?(slot) && !slot.fixed && !@border_rooms.include?(slot.room.id) &&
            (slot.room.purpose_auto? || @zone.released.include?(slot.room.id))
        end
      end

      def bring_staff(pair)
        sides = pair.reject(&:fixed)
        swaps = sides.product(sides.flat_map { |side| movable_staff(side.gender) }.uniq).select { |side, staff| side.gender == staff.gender && swappable?(side, staff) }
        side, staff = swaps.min_by do |one, other|
          [ @hall_staff_rooms.to_a.include?(other.room) ? 1 : 0, one.hallway == other.hallway ? 0 : 1, (@room_order[one.room.id] - @room_order[other.room.id]).abs ]
        end
        return unless side

        swap_rooms(side, staff)
        side
      end

      def swappable?(one, other) = one.occupants.size <= other.room.capacity && other.occupants.size <= one.room.capacity

      def swap_rooms(one, other)
        one.occupants, other.occupants = other.occupants, one.occupants
        one.kind, other.kind = other.kind, one.kind
      end

      def bring_better_staff(slot)
        return if slot.fixed || !(slot.room.purpose_auto? || @zone.released.include?(slot.room.id))

        better = movable_staff(slot.gender).select { |other| staff_rank(other) < staff_rank(slot) }
        return if better.empty?

        nearest = ->(other) { [ staff_rank(other), (@room_order[slot.room.id] - @room_order[other.room.id]).abs ] }
        whole = better.select { |other| swappable?(slot, other) }.min_by(&nearest)
        return swap_rooms(slot, whole) if whole

        source = better.min_by(&nearest)
        best = source.occupants.select { |person| staff_order(person) == staff_rank(source) }
        leaving = slot.occupants.max_by(best.size) { |person| staff_order(person) }
        best = best.first(leaving.size)
        slot.occupants = slot.occupants - leaving + best
        source.occupants = source.occupants - best + leaving
      end

      def bring_counselors_near
        GENDERS.each do |gender|
          slots = @slots.values.select { |slot| slot.gender == gender && adult_slot?(slot) && !slot.fixed && slot.room.purpose_auto? }
          distances = counselor_distances(gender, slots)
          next if distances.empty?

          4.times do
            moved = slots.permutation(2).count { |from, to| from.occupants.dup.count { |person| distances[person] && come_nearer(person, from, to, distances) }.positive? }
            break if moved.zero?
          end
        end
      end

      def counselor_distances(gender, slots)
        homes = @slots.values.select { |slot| slot.kind == :jovenes && slot.gender == gender }
                      .flat_map { |slot| slot.occupants.map { |person| [ person.company_id, slot ] } }.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
        @adults[gender].select { |person| COUNSELOR_ROLES.include?(person.rol) && homes.key?(person.company_id) }.to_h do |person|
          home = homes[person.company_id]
          [ person, slots.to_h do |slot|
            steps = home.sum { |other| (@room_order[other.room.id] - @room_order[slot.room.id]).abs }.fdiv(home.size)
            [ slot.room.id, steps + home.count { |other| other.hallway != slot.hallway }.fdiv(home.size) * OTHER_HALLWAY_STEPS ]
          end ]
        end
      end

      def come_nearer(person, from, to, distances)
        steps = ->(someone, slot) { distances.dig(someone, slot.room.id) || 0 }
        gain = steps.(person, from) - steps.(person, to)
        if to.free.positive? && gain > 0.01 && from.occupants.many? { |other| COUNSELOR_ROLES.include?(other.rol) }
          from.occupants.delete(person)
          to.occupants << person
          return true
        end

        partners = to.occupants.select { |other| COUNSELOR_ROLES.include?(other.rol) || (LOGISTICS_ROLES.include?(other.rol) && !@border_rooms.include?(from.room.id)) }
        partner = partners.max_by { |other| steps.(other, to) - steps.(other, from) }
        return false unless partner && gain + steps.(partner, to) - steps.(partner, from) > 0.01

        from.occupants[from.occupants.index(person)] = partner
        to.occupants[to.occupants.index(partner)] = person
        true
      end

      def warn_hallways_without_staff
        GENDERS.each do |gender|
          @stretches[gender].each do |stretch|
            slots = @slots.values.select { |slot| slot.hallway == stretch.hallway && slot.gender == gender }
            next if stretch.rooms.size < STAFF_ROOM_FROM || slots.empty? || slots.any? { |slot| slot.kind != :jovenes }

            @warnings << "El pasillo #{stretch.hallway.name} no tiene cuarto de #{gender == "M" ? "consejeras" : "consejeros"}: no alcanzan para todos los pasillos."
          end
        end
      end

      def warn_released_rooms
        roles = { "coordinacion" => COORDINATION_ROLES, "comite_logistica" => LOGISTICS_ROLES }
        @slots.each_value do |slot|
          next unless @zone.released.include?(slot.room.id) && slot.occupants.any? { |person| roles[slot.room.purpose].exclude?(person.rol) }

          @warnings << "El cuarto #{slot.room.number} estaba apartado (#{slot.room.purpose_label}), pero faltaban camas y se usó para otras personas."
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

      def label_adult_rooms
        @slots.each_value do |slot|
          next unless adult_slot?(slot)

          roles = slot.occupants.filter_map(&:rol).uniq
          slot.kind = if roles.empty? then :staff
          elsif roles == [ "consejero" ] then :consejeros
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
        unfit = affected.any? { |slot| slot.lone? || slot.free.negative? || (slot.occupants.empty? && @border_rooms.include?(slot.room.id)) }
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
        stretch_rooms(from.gender).select { |room| !taken?(room) && halls.include?(@hall_by_id[room.hallway_id]) }
             .map { |room| Slot.new(room: room, hallway: @hall_by_id.fetch(room.hallway_id), kind: from.kind, gender: from.gender, occupants: []) }
      end

      def local_cost(slots)
        groups = @evaluator.hallway_wide? ? slots.map(&:hallway).uniq.map { |hall| hallway_occupants(hall) } : []
        @evaluator.cost(slots, hallway_groups: groups) + slots.count(&:mixed?) * MIXED_ROOM_COST +
          slots.sum(&:lone_members) * LONE_MEMBER_COST + slots.count(&:pair?) * PAIR_COST
      end
  end
end
