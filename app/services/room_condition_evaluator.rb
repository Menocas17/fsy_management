class RoomConditionEvaluator
  OBLIGATORY_COST = 400
  PREFERENCE_COST = 2

  Miss = Data.define(:person, :room_number)
  Result = Data.define(:condition, :applicable, :misses, :units) do
    def skipped? = applicable.zero?
    def met? = misses.empty?
    def complying = applicable - misses.map { |miss| miss.person.id }.uniq.size
  end
  CurrentSlot = Struct.new(:room, :hallway, :occupants, :kind, keyword_init: true)

  attr_reader :conditions

  def self.current(conditions = RoomCondition.enabled.ordered.to_a)
    return [] if conditions.empty?

    hallways = Hallway.ordered.includes(:rooms).to_a
    people = RoomPlanner.people
    by_room = people.select { |person| person.room.present? }.group_by(&:room)
    slots = hallways.flat_map do |hall|
      hall.rooms.filter_map do |room|
        occupants = by_room[room.number]
        CurrentSlot.new(room: room, hallway: hall, occupants: occupants, kind: occupants.all?(&:joven?) ? :jovenes : :staff) if occupants
      end
    end
    evaluator = new(conditions: conditions, planned_ids: people.map(&:id), hallways: hallways)
    evaluator.prepare(slots)
    evaluator.results(slots)
  end

  def initialize(conditions:, planned_ids:, hallways:, arrived_ids: nil)
    @conditions = conditions
    @planned = planned_ids.to_set
    @hallways = hallways
    @arrived_ids = arrived_ids&.to_set
    @matches = {}
    @lists = {}
    @near = {}
    @position = {}
    @from_end = {}
    hallways.each do |hall|
      hall.rooms.each_with_index do |room, index|
        @position[room.id] = index + 1
        @from_end[room.id] = hall.rooms.size - index
      end
    end
    @hallway_wide, @per_slot = conditions.partition { |condition| condition.roles? && condition.scope == "pasillo" }
  end

  def any? = @conditions.any?

  def prepare(slots)
    @staff_positions = slots.reject { |slot| slot.kind == :jovenes }.group_by { |slot| slot.hallway.id }
                            .transform_values { |list| list.map { |slot| @position[slot.room.id] } }
  end

  def matches?(condition, person)
    return false unless @planned.include?(person.id)

    @matches.fetch([ condition.object_id, person.id ]) do
      @matches[[ condition.object_id, person.id ]] = condition.who_lines.all? { |line| line_true?(line, :who, person_value(line["field"], person)) }
    end
  end

  def place_ok?(condition, slot)
    condition.place_lines.all? { |line| line_true?(line, :place, place_value(line["field"], slot)) }
  end

  def weight(condition) = condition.obligatoria? ? OBLIGATORY_COST : PREFERENCE_COST

  def hallway_wide? = @hallway_wide.any?

  def cost(slots, hallway_groups: [])
    slots.sum { |slot| @per_slot.sum { |condition| units_in(condition, slot.occupants, slot) * weight(condition) } } +
      hallway_groups.sum { |occupants| @hallway_wide.sum { |condition| units_in(condition, occupants, nil) * weight(condition) } }
  end

  def misses_in(condition, occupants, slot)
    matched = occupants.select { |person| matches?(condition, person) }
    return [] if matched.empty?

    case condition.kind
    when "lugar"
      ok = place_ok?(condition, slot)
      (condition.negated? ? ok : !ok) ? matched : []
    when "grupo" then group_misses(condition, matched)
    when "roles"
      others = occupants.select { |person| condition.other_roles.include?(person.rol) }
      matched.select { |person| others.any? { |other| !other.equal?(person) } }
    end
  end

  def units_in(condition, occupants, slot)
    misses = misses_in(condition, occupants, slot)
    return misses.size unless condition.grupo? && misses.any?

    matched = occupants.select { |person| matches?(condition, person) }
    if condition.group_field == "edad"
      ages = matched.filter_map(&:age).sort
      ages.size - ages.each_index.map { |start| ages[start..].count { |age| age - ages[start] <= condition.limit } }.max.to_i
    else
      matched.group_by { |person| person_value(condition.group_field, person) }.except(nil)
             .sum { |_, group| [ group.size - condition.limit, 0 ].max }
    end
  end

  def results(slots)
    prepare(slots)
    @conditions.map do |condition|
      applicable = slots.sum { |slot| slot.occupants.count { |person| matches?(condition, person) } }
      groups = if condition.roles? && condition.scope == "pasillo"
        slots.group_by(&:hallway).values.map { |list| [ list.flat_map(&:occupants), nil, list ] }
      else
        slots.map { |slot| [ slot.occupants, slot, [ slot ] ] }
      end
      room_of = slots.each_with_object({}) { |slot, map| slot.occupants.each { |person| map[person.id] = slot.room.number } }
      misses = groups.flat_map { |occupants, slot, _| misses_in(condition, occupants, slot) }.uniq
      units = groups.sum { |occupants, slot, _| units_in(condition, occupants, slot) }
      Result.new(condition: condition, applicable: applicable, units: units,
                 misses: misses.map { |person| Miss.new(person: person, room_number: room_of[person.id]) })
    end
  end

  def person_value(field, person)
    case field
    when "rol" then person.rol
    when "genero" then person.gender
    when "edad" then person.age
    when "compania" then person.company&.number
    when "estaca" then person.stake
    when "barrio" then person.ward
    when "llego" then arrived_ids.include?(person.id) ? "si" : "no"
    when "condicion" then person.critical_medical_labels
    end
  end

  def place_value(field, slot)
    room = slot.room
    case field
    when "pasillo" then slot.hallway.id.to_s
    when "genero_pasillo" then slot.hallway.gender || "auto"
    when "cuarto" then room.number
    when "capacidad" then room.capacity
    when "posicion" then @position[room.id]
    when "posicion_final" then @from_end[room.id]
    when "distancia_staff"
      positions = @staff_positions&.fetch(slot.hallway.id, nil)
      positions&.map { |position| (position - @position[room.id]).abs }&.min
    when "cerca_de" then near_places(room)
    end
  end

  private
    def arrived_ids
      @arrived_ids ||= Checkin.distinct.pluck(:participant_id).to_set
    end

    def near_places(room)
      @near[room.number] ||= begin
        map = HotelMap.current
        shape = map.room(room.number)
        if shape
          spots = map.places.map { |place| [ place.code, place.x, place.y ] } +
                  map.emergency.map { |zone| [ "emergencia-#{zone["code"]}", zone["x"], zone["y"] ] }
          spots.select { |_, x, y| Math.hypot(shape.x - x, shape.y - y) <= RoomCondition::NEAR_PLACE_DISTANCE }.map(&:first)
        else
          []
        end
      end
    end

    def line_true?(line, section, actual)
      field = RoomCondition.field_for(section, line["field"])
      case field.type
      when :number
        return false if actual.nil?

        value, other = line["value"].to_i, line["value2"].to_i
        case line["op"]
        when "igual" then actual == value
        when "distinto" then actual != value
        when "mayor" then actual > value
        when "menor" then actual < value
        when "desde" then actual >= value
        when "hasta" then actual <= value
        when "entre" then actual.between?(value, other)
        end
      when :list
        numbers = @lists[line["value"]] ||= Hallway.parse_numbers(line["value"]).to_set
        numbers.include?(actual.to_s) == (line["op"] == "es_uno_de")
      else
        hit = (Array(actual).map(&:to_s) & line["values"]).any?
        line["op"] == "es_uno_de" ? hit : !hit
      end
    end

    def group_misses(condition, matched)
      if condition.group_field == "edad"
        ages = matched.filter_map(&:age)
        ages.any? && ages.max - ages.min > condition.limit ? matched : []
      else
        matched.group_by { |person| person_value(condition.group_field, person) }.except(nil)
               .select { |_, group| group.size > condition.limit }.values.flatten
      end
    end
end
