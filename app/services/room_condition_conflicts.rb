class RoomConditionConflicts
  DYNAMIC_FIELDS = %w[distancia_staff].freeze

  def initialize(condition, others: nil, show_special: false, people: nil, hallways: nil)
    @condition = condition
    @others = (others || RoomCondition.enabled.ordered.to_a).reject { |other| other.equal?(condition) || (other.id && other.id == condition.id) }
    @show_special = show_special
    @hallways = hallways || Hallway.ordered.includes(:rooms).to_a
    @held = BedHold.group(:room_id).count
    @people = people || RoomPlanner.people
    @evaluator = RoomConditionEvaluator.new(conditions: [ condition, *@others ], planned_ids: @people.map(&:id), hallways: @hallways)
    @evaluator.prepare([])
  end

  def warnings
    @warnings ||= [ nobody, *place_warnings, *other_rules, *company_clash, *roles_warnings, *special_rules ].compact
  end

  private
    attr_reader :condition

    def matched(rule = condition) = (@matched ||= {})[rule.object_id] ||= @people.select { |person| @evaluator.matches?(rule, person) }

    def usable_rooms
      @usable_rooms ||= @hallways.flat_map { |hall| hall.rooms.reject { |room| room.purpose_fuera_de_uso? || room.purpose_matrimonio_area? }.map { |room| [ room, hall ] } }
    end

    def static?(rule) = rule.lugar? && rule.place_lines.none? { |line| DYNAMIC_FIELDS.include?(line["field"]) }

    def allowed_rooms(rule)
      (@allowed ||= {})[rule.object_id] ||= usable_rooms.select do |room, hall|
        @evaluator.place_ok?(rule, RoomConditionEvaluator::CurrentSlot.new(room: room, hallway: hall, occupants: [], kind: :jovenes)) != rule.negated?
      end
    end

    def nobody
      "Hoy nadie cumple «Quiénes»: la regla no tendría a quién aplicarse." if condition.who_lines.any? && matched.empty?
    end

    def place_warnings
      return [] unless static?(condition) && @hallways.any?

      allowed = allowed_rooms(condition)
      return [ "Ningún cuarto del hotel queda permitido con «Dónde»: nadie podría cumplirla." ] if allowed.empty?

      Participant.genders.keys.filter_map do |gender|
        people = matched.select { |person| person.gender == gender }
        next if people.empty?

        beds = allowed.select { |room, hall| hall.gender.nil? || hall.gender == gender }
                      .select { |room, _| people.all?(&:joven?) ? room.purpose_auto? : true }.sum { |room, _| [ room.capacity - @held.fetch(room.id, 0), 0 ].max }
        word = gender == "M" ? "mujeres" : "hombres"
        if beds.zero?
          "Los cuartos que permite «Dónde» están en pasillos del otro género: las #{people.size} #{word} que cumplen «Quiénes» no caben ahí."
        elsif people.size > beds
          "No alcanzan las camas: son #{people.size} #{word} y los cuartos que permite «Dónde» tienen #{beds} camas para #{word}."
        end
      end
    end

    def other_rules
      return [] unless static?(condition) && allowed_rooms(condition).any?

      @others.select { |other| static?(other) }.filter_map do |other|
        shared = matched & matched(other)
        next if shared.empty?
        next if (allowed_rooms(condition).map(&:first) & allowed_rooms(other).map(&:first)).any?

        "Contradice la regla n.º #{other.number}: #{shared.size == 1 ? "1 persona cumple" : "#{shared.size} personas cumplen"} las dos y ningún cuarto satisface ambas. #{yields_note(other)}"
      end
    end

    def yields_note(other)
      if condition.strength == other.strength then "Se queda la primera que se pueda cumplir."
      elsif condition.preferencia? then "Como esta es preferencia, cede."
      else "Como la n.º #{other.number} es preferencia, cede."
      end
    end

    def company_clash
      return unless condition.grupo? && condition.group_field == "compania" && matched.any?(&:joven?)

      condition.obligatoria? ? "Choca con mantener las compañías juntas: como es obligatoria, ganará y habrá cuartos con varias compañías." :
                               "Choca con mantener las compañías juntas: como es preferencia, cederá casi siempre."
    end

    def roles_warnings
      return [] unless condition.roles?

      roles = matched.map(&:rol).uniq
      list = []
      if roles.any? && condition.scope == "cuarto" && (roles - [ "joven" ]).empty? != (condition.other_roles - [ "joven" ]).empty?
        list << "Jóvenes y staff nunca comparten cuarto: esta regla ya se cumple sola."
      end
      list << "Quienes tienen el mismo rol tampoco podrían compartir #{condition.scope} entre sí." if (roles & condition.other_roles).any?
      list
    end

    def special_rules
      return [] unless @show_special && static?(condition)

      ids = matched.map(&:id).to_set
      RoomRule.juntos.where(participant_id: ids).or(RoomRule.juntos.where(other_id: ids)).ordered.filter_map do |rule|
        next if ids.include?(rule.participant_id) && ids.include?(rule.other_id)

        "Choca con la regla especial n.º #{rule.number}: solo una de esas dos personas cumple «Quiénes»."
      end
    end
end
