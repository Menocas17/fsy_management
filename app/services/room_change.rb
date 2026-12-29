class RoomChange
  COUPLE_ROLES = RoomPlanner::COUPLES.values.freeze

  Alert = Data.define(:place, :text)
  BrokenCondition = Data.define(:condition, :people)
  Result = Data.define(:status, :change)

  attr_reader :person, :partner, :room, :from

  def self.apply(person:, number:, from:, partner: nil, permission: nil, special_rules: false)
    ids = [ person.id, partner&.id ].compact
    Participant.transaction do
      # Los cuartos se bloquean siempre en el mismo orden: dos cambios a la vez esperan en vez de ocupar la misma cama.
      Room.where(number: [ number, from ].compact_blank).order(:id).lock.load
      people = Participant.coming.where(id: ids).order(:id).lock.index_by(&:id)
      room = Room.includes(:hallway).find_by(number: number)
      person, partner = people[person.id], people[partner&.id]
      change = new(person: person, room: room, partner: partner, special_rules: special_rules) if person && room

      next Result.new(:stale, change) if change.nil? || change.stale?(from: from, partner_expected: ids.size > 1)
      next Result.new(:held, change) if change.held_room
      next Result.new(:full, change) if change.full?
      next Result.new(:needs_permission, change) if change.warnings? && permission != change.digest

      change.save!
      Result.new(:done, change)
    end
  end

  def initialize(person:, room:, partner: nil, special_rules: false)
    @person = person
    @room = room
    @partner = partner
    @from = person.room.presence
    @special_rules = special_rules
  end

  def swap? = partner.present?
  def to = room.number
  def full? = !swap? && before.fetch(to, []).size + room.held_beds >= room.capacity

  def held_room = [ room, (from_room if swap?) ].compact.find(&:purpose_matrimonio_area?)

  def stale?(from:, partner_expected:)
    self.from != from.presence || self.from == to || (partner_expected && partner&.room != to)
  end

  def alerts
    @alerts ||= destination_alerts + source_alerts + placement_alerts
  end

  def broken_conditions
    @broken_conditions ||= begin
      conditions = RoomCondition.enabled.ordered.to_a
      if conditions.empty?
        []
      else
        everyone = (before.values.flatten + moved).uniq
        evaluator = RoomConditionEvaluator.new(conditions: conditions, planned_ids: everyone.map(&:id), hallways: hallways)
        was = evaluator.results(slots(before)).map { |result| result.misses.map(&:person) }
        evaluator.results(slots(after)).each_with_index.filter_map do |result, index|
          people = result.misses.map(&:person).select { |miss| moved.include?(miss) || was[index].exclude?(miss) }
          BrokenCondition.new(result.condition, people) if people.any?
        end
      end
    end
  end

  def broken_special_rules
    @broken_special_rules ||= @special_rules ? find_broken_special_rules : []
  end

  def warnings? = alerts.any? || broken_conditions.any? || broken_special_rules.any?

  def digest
    seen = [ person.id, partner&.id, from, to, alerts.map(&:to_h), broken_special_rules,
             broken_conditions.map { |broken| [ broken.condition.id, broken.condition.updated_at.to_f, broken.people.map(&:id).sort ] } ]
    Digest::SHA256.hexdigest(seen.to_json)[0, 16]
  end

  def save!
    now = Time.current
    person.update_columns(room: to, updated_at: now)
    partner&.update_columns(room: from, updated_at: now)
  end

  def summary
    text = if swap?
      "Intercambió a #{person.full_name} (#{place_name(from)}) con #{partner.full_name} (cuarto #{to})"
    elsif from
      "Movió a #{person.full_name} del cuarto #{from} al #{to}"
    else
      "Puso a #{person.full_name} en el cuarto #{to}"
    end
    notes = alerts.map { |alert| [ alert.place, alert.text ].compact.join(": ") } +
            broken_conditions.map { |broken| "regla n.º #{broken.condition.number}" }
    notes.any? ? "#{text}, con permiso a pesar de: #{notes.join("; ")}" : text
  end

  private
    def moved = [ person, partner ].compact

    def place_name(number) = number ? "cuarto #{number}" : "sin cuarto"

    def from_room
      return @from_room if defined?(@from_room)

      @from_room = from && Room.includes(:hallway).find_by(number: from)
    end

    def hallways
      @hallways ||= Hallway.where(id: [ room.hallway_id, from_room&.hallway_id ].compact.uniq).ordered.includes(:rooms).to_a
    end

    def before
      @before ||= Participant.where(room: hallways.flat_map { |hall| hall.rooms.map(&:number) } | [ from, to ].compact)
                             .includes(:company).order(:first_name, :last_name, :id).group_by(&:room)
    end

    def after
      @after ||= before.transform_values { |people| people - moved }.tap do |rooms|
        rooms[to] = [ *rooms[to], person ]
        rooms[from] = [ *rooms[from], partner ] if partner && from
      end
    end

    def slots(by_room)
      hallways.flat_map do |hall|
        hall.rooms.filter_map do |hotel_room|
          people = by_room[hotel_room.number]
          next if people.blank?

          RoomConditionEvaluator::CurrentSlot.new(room: hotel_room, hallway: hall, occupants: people,
                                                  kind: people.all?(&:joven?) ? :jovenes : :staff)
        end
      end
    end

    def issues(people, hotel_room)
      people = people.to_a
      list = Room.issues_for(people, hotel_room)
      list << "Hombres y mujeres del staff" if staff_genders_mixed?(people)
      list
    end

    def staff_genders_mixed?(people)
      return false if people.any?(&:joven?) || people.map(&:gender).uniq.size < 2

      roles = people.map(&:rol).uniq
      !(roles.one? && COUPLE_ROLES.include?(roles.first))
    end

    def destination_alerts
      places = [ [ to, room ] ]
      places << [ from, from_room ] if swap? && from
      places.flat_map { |number, hotel_room| issues(after[number], hotel_room).map { |text| Alert.new("Cuarto #{number}", text) } }
    end

    def source_alerts
      return [] if swap? || from.nil?

      (issues(after[from], from_room) - issues(before[from], from_room)).map { |text| Alert.new("Cuarto #{from}", text) }
    end

    def placement_alerts
      list = [ [ person, room ], ([ partner, from_room ] if partner && from_room) ].compact.filter_map do |who, hotel_room|
        gender = hotel_room.hallway.gender
        next if gender.nil? || gender == who.gender || COUPLE_ROLES.include?(who.rol)

        Alert.new("Cuarto #{hotel_room.number}", "#{who.full_name} queda en un pasillo de #{Hallway::GENDER_LABELS[gender].downcase}")
      end
      list << Alert.new(nil, "#{partner.full_name} se queda sin cuarto") if partner && from.nil?
      list
    end

    def find_broken_special_rules
      ids = moved.map(&:id)
      new_room = { person.id => to }
      new_room[partner.id] = from if partner
      RoomRule.where(participant_id: ids).or(RoomRule.where(other_id: ids)).ordered.includes(:participant, :other).filter_map do |rule|
        next unless rule.participant && rule.other

        rooms = rule.people.map { |who| new_room.fetch(who.id) { who.room.presence } }
        rule.number if rooms.all? && !RoomRule.met?(rule.kind, *rooms)
      end
    end
end
