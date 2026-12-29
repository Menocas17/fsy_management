class StaffRoomList
  HOLD = "apartar".freeze
  SKIP = "fuera".freeze

  Entry = Struct.new(:row, :room, :participant, :status, :candidates, :choice, :problem, keyword_init: true) do
    def placed? = participant.present? && problem.nil?
    def held? = choice == HOLD && problem.nil?
    def doubt? = %i[doubt chosen].include?(status)
    def area? = room.present? && room.purpose_matrimonio_area?
    def hold_name = row.name || BedHold::UNNAMED
  end

  ROLES = [
    [ /\Ac?asis/, "consejero_asistente" ], [ /\Acons/, "consejero" ], [ /\Aca\z/, "auxiliar" ], [ /\Acoordinador[a]?\z/, "coordinador" ],
    [ /\Adirector(?:a|es)?\z/, "director" ], [ /\Ad\S* (?:de )?logistica\z/, "director_logistica" ], [ /\Alogistica\z/, "logistica" ]
  ].freeze
  COUPLE_ROLES = RoomPlanner::COUPLES.values.freeze
  MAX_CANDIDATES = 6

  attr_reader :rows, :entries

  def self.dump(rows) = rows.map(&:to_h).to_json

  def self.load(json)
    rows = JSON.parse(json.to_s)
    raise JSON::ParserError, "no es una lista" unless rows.is_a?(Array) && rows.all? { |row| row.is_a?(Hash) && row["room"].is_a?(String) }

    rows.map { |row| StaffRoomSheet::Row.new(**row.symbolize_keys.slice(*StaffRoomSheet::Row.members)) }
  end

  def initialize(rows, choices: {}, compare_companies: true)
    @rows = rows
    @choices = choices.to_h
    @compare_companies = compare_companies
    @rooms = Room.includes(:hallway).to_a
    @staff = Participant.where.not(rol: :joven).includes(:company).order(:first_name, :last_name, :id).to_a
    @words = @staff.to_h { |person| [ person.id, words(person.full_name) ] }
    @entries = rows.map { |row| entry_for(row) }
    flag_repeated
  end

  def staff = @staff
  def placed = entries.select(&:placed?)
  def held = entries.select(&:held?)
  def doubts = entries.select { |entry| entry.doubt? && !entry.area? }
  def area = entries.select(&:area?)
  def undecided = doubts.select { |entry| entry.choice.nil? }
  def problems = entries.select { |entry| entry.problem && (entry.room.nil? || !entry.doubt?) }
  def left_out(reserve: []) = entries.reject { |entry| entry.placed? || entry.held? || entry.choice == SKIP || reserve.include?(entry.room&.number) }
  def repeated_choice = entries.find { |entry| entry.status == :chosen && entry.problem }

  def crowded
    entries.select(&:room).group_by(&:room).select { |room, group| group.none?(&:problem) && group.size > room.capacity }
           .transform_values(&:size)
  end

  def reservable
    entries.select(&:room).group_by(&:room).filter_map do |room, group|
      room if !room.purpose_matrimonio_area? && group.all?(&:doubt?)
    end
  end

  def displaced(reserve: [])
    numbers = (placed + held).map { |entry| entry.room.number } | reserve
    Participant.where(room: numbers).where.not(id: placed.map { |entry| entry.participant.id }).order(:first_name, :last_name).to_a
  end

  def others
    listed = placed.map { |entry| entry.participant.id }
    @staff.select { |person| person.room.present? && listed.exclude?(person.id) }
  end

  def fingerprint
    listed = entries.filter_map { |entry| entry.room&.number }.uniq
    holds = BedHold.order(:id).pluck(:id, :room_id)
    jovenes = Participant.joven.where(room: listed).order(:id).pluck(:id, :room)
    people = @staff.sort_by(&:id).map { |person| [ person.id, person.full_name, person.rol, person.gender, person.company_id, person.room ] }
    Digest::SHA256.hexdigest([ people, jovenes, holds, @rooms.sort_by(&:id).map { |room| [ room.id, room.number, room.capacity, room.purpose ] } ].to_json)[0, 16]
  end

  def apply!(reserve: [], clear_others: false)
    now = Time.current
    leaving = displaced(reserve: reserve).map(&:id)
    leaving |= others.map(&:id) if clear_others
    Participant.where(id: leaving).update_all(room: nil, updated_at: now)
    placed.group_by { |entry| entry.room.number }.each do |number, group|
      Participant.where(id: group.map { |entry| entry.participant.id }).update_all(room: number, updated_at: now)
    end
    placed.map(&:room).uniq.select(&:purpose_matrimonio_area?).each(&:purpose_auto!)
    @rooms.select { |room| reserve.include?(room.number) }.each(&:purpose_matrimonio_area!)
    hold_beds!(reserve)
    leaving.size
  end

  private
    def hold_beds!(reserve)
      touched = (placed + held).map(&:room) | @rooms.select { |room| reserve.include?(room.number) }
      BedHold.where(room: touched).destroy_all
      entries.each do |entry|
        next if entry.placed? || entry.choice == SKIP || !(entry.held? || reserve.include?(entry.room&.number))

        entry.room.bed_holds.create!(name: entry.hold_name.first(BedHold::NAME_MAX), note: entry.row.position.to_s.first(BedHold::NAME_MAX), gender: entry.row.gender)
      end
    end

    def entry_for(row)
      entry = Entry.new(row: row, room: hotel_room(row.room), candidates: [])
      entry.problem = room_problem(entry.room, row.room)
      return entry if entry.problem

      found = row.couple ? spouse(row) : same_person(row)
      return entry.tap { entry.participant, entry.status = found, :found } if found && !entry.area?

      entry.status = :doubt
      entry.candidates = [ found, *candidates(row) ].compact.uniq
      choose(entry, @choices.fetch(row.key) { found&.id || (HOLD if entry.area? || entry.candidates.empty?) }.presence)
    end

    def choose(entry, choice)
      entry.choice = choice
      entry.participant = @staff.find { |member| member.id == choice }
      entry.status = :chosen if entry.participant
      entry
    end

    def hotel_room(number)
      @rooms.find { |room| room.number.casecmp?(number) } ||
        (@rooms.find { |room| room.number.match?(/\A\d+\z/) && room.number.to_i == number.to_i } if number.match?(/\A\d+\z/))
    end

    def room_problem(room, number)
      if room.nil? then "El cuarto #{number} no está en el hotel"
      elsif room.purpose_fuera_de_uso? then "El cuarto #{room.number} está fuera de uso"
      end
    end

    def flag_repeated
      placed.group_by { |entry| entry.participant.id }.each_value do |group|
        next if group.one?

        group.each { |entry| entry.problem = "#{entry.participant.full_name} viene #{group.size} veces en la lista" }
      end
    end

    def same_person(row)
      wanted = words(row.name)
      return if row.first_name.blank? || row.last_name.blank?

      exact = @staff.select { |person| wanted.subset?(@words[person.id]) }
      exact = narrow(exact) { |person| row.gender.nil? || person.gender == row.gender }
      exact = narrow(exact) { |person| same_position?(person, row) }
      return (exact.first if exact.one? && (row.gender.nil? || exact.first.gender == row.gender)) if exact.any?

      # Un nombre mal escrito solo se da por bueno si además es el consejero de esa misma compañía.
      close = @staff.select { |person| person.gender == row.gender && counselor_of?(person, row) && similar?(row.first_name, person) && similar?(row.last_name, person) }
      close.first if close.one?
    end

    def spouse(row)
      role = role_of(row.position)
      return unless COUPLE_ROLES.include?(role)

      couple = @staff.select { |person| person.rol == role }
      own = couple.select { |person| person.gender == row.gender }
      own.first if own.one? && couple.any? { |person| words(row.last_name).subset?(@words[person.id]) }
    end

    def candidates(row)
      scored = @staff.filter_map do |person|
        next if row.gender && person.gender != row.gender

        first = similar?(row.first_name, person)
        last = similar?(row.last_name, person)
        exact_place = counselor_of?(person, row) || (row.couple && role_of(row.position) == person.rol)
        next unless last || exact_place || (first && same_position?(person, row))

        [ person, (first ? 2 : 0) + (last ? 3 : 0) + (exact_place ? 3 : 0) + (same_position?(person, row) ? 1 : 0) ]
      end
      scored.sort_by.with_index { |(_, score), index| [ -score, index ] }.first(MAX_CANDIDATES).map(&:first)
    end

    def narrow(people, &test)
      people.one? ? people : (people.select(&test).presence || people)
    end

    def role_of(position)
      text = ImportRowEvaluator.normalize(position).gsub(/[\d.]+/, " ").squish
      ROLES.find { |pattern, _| text.match?(pattern) }&.last
    end

    def same_position?(person, row)
      role_of(row.position) == person.rol && (number_of(row).nil? || !person.consejero? || !@compare_companies || counselor_of?(person, row))
    end

    def counselor_of?(person, row)
      number = number_of(row)
      @compare_companies && number.present? && person.consejero? && role_of(row.position) == "consejero" && person.company&.number == number
    end

    def number_of(row) = row.position.to_s[/\d+/]&.to_i

    def words(text)
      Set.new(ImportRowEvaluator.normalize(text).gsub(/[^a-z0-9]+/, " ").split)
    end

    def similar?(text, person)
      wanted = words(text)
      wanted.any? && wanted.all? { |word| @words[person.id].any? { |own| close?(word, own) } }
    end

    def close?(word, own)
      return true if word == own

      shortest = [ word, own ].map(&:length).min
      shortest >= 4 && DidYouMean::Levenshtein.distance(word, own) <= (shortest > 5 ? 2 : 1)
    end
end
