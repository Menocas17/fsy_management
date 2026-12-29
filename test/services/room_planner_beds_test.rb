require "test_helper"

class RoomPlannerBedsTest < ActiveSupport::TestCase
  STAFF = %w[consejero coordinador auxiliar consejero_asistente].freeze

  setup do
    @companies = (1..50).map { |number| Company.create!(number: 1000 + number) }
  end

  test "the hotel full to the last bed fits the jovenes, with the D5 rooms for logistics or for jovenes" do
    people = event(girls: 298, boys: 299, women: 50, men: 39, logistics_women: 12, logistics_men: 8)
    { comite_logistica: 722, auto: 722 }.each do |purpose, beds|
      load_hotel(purpose)
      assert_equal beds, usable_rooms.sum(&:capacity)
      assert_equal beds, people.size

      plan = plan_for(people)
      assert_operator plan.unplaced.size, :<=, 2, "sin una sola cama de margen, no mezclar géneros puede costar un par (D5 #{purpose})"
      assert plan.unplaced.all? { |person, _| person.logistica? }
      assert_genders_apart(plan)
      assert_empty unstaffed_borders(plan)
      next if purpose == :auto

      reserved = plan.slots.values.select { |slot| %w[195 196].include?(slot.room.number) }
      assert_equal [ %w[logistica], %w[logistica] ], reserved.map { |slot| slot.occupants.map(&:rol).uniq }
    end
  end

  test "with a few beds to spare nobody is left out and the hotel has a single change from women to men" do
    load_hotel(:auto)
    [ [ 290, 296 ], [ 325, 255 ], [ 250, 325 ] ].each do |girls, boys|
      plan = plan_for(event(girls: girls, boys: boys, women: 50, men: 45, logistics_women: 10, logistics_men: 10))

      assert_empty plan.unplaced
      assert_equal 1, assert_genders_apart(plan)
      assert_empty unstaffed_borders(plan)
    end
  end

  test "a gender that overflows its hallway takes the end of the other's, never the middle" do
    hotel([ 4 ] * 6, [ 4 ] * 4, [ 4 ] * 6)
    Hallway.find_by!(name: "P1").update!(gender: "M")
    Hallway.find_by!(name: "P2").update!(gender: "H")
    Hallway.find_by!(name: "P3").update!(gender: "M")

    plan = plan_for(people_of("joven", "M", 32) + people_of("joven", "H", 20) + people_of("consejero", "M", 4) + people_of("consejero", "H", 4))

    assert_empty plan.unplaced
    assert_genders_apart(plan)
    assert plan.slots.values.select(&:spill).any?
  end

  test "in a mixed hallway a staff room sits between the genders: counselors, else auxiliares, else logistics" do
    hotel([ 4 ] * 9)
    jovenes = people_of("joven", "M", 12) + people_of("joven", "H", 8)
    staff = %w[consejero auxiliar logistica].index_with { |rol| people_of(rol, "M", 4) + people_of(rol, "H", 4) }

    [ %w[consejero auxiliar], %w[consejero logistica], %w[auxiliar logistica], %w[logistica] ].each do |roles|
      8.times do |seed|
        plan = plan_for(jovenes + staff.values_at(*roles).flatten, seed: seed)

        assert_empty plan.unplaced
        assert_genders_apart(plan)
        between = borders(plan).flatten.flat_map(&:occupants).reject(&:joven?).map(&:rol)
        assert_includes between, roles.first, "#{roles} vuelta #{seed}"
      end
    end
  end

  test "a mixed hallway without anybody from the staff to put between the genders is announced" do
    hotel([ 4 ] * 4)
    plan = plan_for(people_of("joven", "M", 8) + people_of("joven", "H", 8))

    assert_empty plan.unplaced
    assert_equal [ "P1" ], unstaffed_borders(plan)
    assert plan.warnings.any? { |warning| warning.start_with?("El pasillo P1 es mixto y no quedó un cuarto de staff") }
  end

  test "with more people than beds only the extra ones are left out, all of them logistics, and it says so" do
    people = event(girls: 300, boys: 300, women: 50, men: 40, logistics_women: 12, logistics_men: 12)
    %i[comite_logistica auto].each do |purpose|
      load_hotel(purpose)
      plan = plan_for(people)

      assert_includes (people.size - 722)..(people.size - 720), plan.unplaced.size
      assert_genders_apart(plan)
      assert_equal [ "logistica" ], plan.unplaced.map { |person, _| person.rol }.uniq
      assert_equal plan.unplaced.size, plan.warnings.filter_map { |warning| warning[/\AFaltan? (\d+) camas? para logística/, 1]&.to_i }.sum
    end
  end

  test "reserved rooms are shared out between the women and the men of the committee" do
    hotel([ 8, 8 ], [ 4 ] * 6)
    Room.where(capacity: 8).update_all(purpose: Room.purposes[:comite_logistica])
    committee = people_of("logistica", "M", 12) + people_of("logistica", "H", 8)

    plan = plan_for(committee + people_of("joven", "M", 8) + people_of("joven", "H", 8))

    assert_empty plan.unplaced
    reserved = plan.slots.values.select { |slot| slot.room.capacity == 8 }
    assert_equal %w[H M], reserved.map(&:gender).sort
    assert reserved.all? { |slot| slot.free.zero? }
  end

  test "a reserved room is handed over only when beds run out, and it says which" do
    hotel([ 4, 4, 4 ], [ 4, 4 ])
    Room.find_by!(number: "101").update!(purpose: :comite_logistica)
    logistics = people_of("logistica", "H", 2)

    plan = plan_for(people_of("joven", "M", 8) + people_of("joven", "H", 4) + logistics)
    assert_empty plan.unplaced
    assert_equal logistics.to_set, plan.slot_for(Room.find_by!(number: "101")).occupants.to_set
    assert plan.warnings.none? { |warning| warning.include?("estaba apartado") }

    plan = plan_for(people_of("joven", "M", 12) + people_of("joven", "H", 8) + logistics)
    assert_equal logistics.map(&:id).sort, plan.unplaced.map { |person, _| person.id }.sort
    assert plan.warnings.any? { |warning| warning.start_with?("El cuarto 101 estaba apartado") }
  end

  test "nobody takes the end of the other gender's hallway while a whole room of their own is free" do
    hotel([ 4 ] * 5, [ 4 ] * 5)
    Hallway.find_by!(name: "P1").update!(gender: "M")
    Room.find_by!(number: "205").bed_holds.create!(name: "Sin Ficha", gender: "M")
    people = people_of("joven", "M", 12) + people_of("joven", "H", 8) + people_of("consejero", "M", 2) + people_of("consejero", "H", 2)

    6.times do |seed|
      plan = plan_for(people, seed: seed)
      assert_empty plan.unplaced
      girls = plan.slots.values.select { |slot| slot.gender == "M" && slot.occupants.any? { |person| !person.held_bed } }
      assert_equal [ "P1" ], girls.map { |slot| slot.hallway.name }.uniq, "vuelta #{seed}"
    end
  end

  test "with beds to spare companies stay in one hallway, nobody sleeps in twos nor alone among another company" do
    load_hotel(:comite_logistica)
    people = event(girls: 220, boys: 200, women: 50, men: 50, logistics_women: 8, logistics_men: 8)
    plan = plan_for(people)

    assert_empty plan.unplaced
    assert_equal [ 0, 0, 0, 0 ], [ plan.lone_rooms, plan.split_companies, plan.pair_rooms, plan.lone_members ]
    order = Hallway.ordered.includes(:rooms).flat_map(&:rooms)
    rooms = plan.jovenes_slots.flat_map { |slot| slot.occupants.map { |person| [ [ person.company_id, slot.gender ], order.index(slot.room) ] } }
    rooms.group_by(&:first).each_value do |pairs|
      assert pairs.map(&:last).uniq.sort.each_cons(2).all? { |one, other| other == one + 1 }, "la compañía queda en cuartos seguidos"
    end
  end

  test "someone whose ficha has no gender is announced instead of vanishing" do
    hotel([ 4, 4 ])
    nobody = people_of("logistica", nil, 1).first
    plan = plan_for(people_of("joven", "M", 4) + [ nobody ])

    assert_equal [ [ nobody, "Su ficha no dice si es hombre o mujer" ] ], plan.unplaced
    stored = Participant.first
    stored.update_columns(gender: nil)
    assert_includes RoomPlanner.people, stored
  end

  test "with the staff kept, everyone is still accounted for" do
    hotel([ 4, 4, 4 ])
    kept = people_of("consejero", "M", 2).each { |person| person.room = "101" }
    outside = people_of("logistica", "H", 1).each { |person| person.room = "Casa" }
    people = kept + outside + people_of("joven", "M", 12)
    plan = RoomPlanner.new(people: people, keep_staff: true, rules: [], conditions: []).call

    assert_equal outside, plan.kept_outside
    assert_equal 4, plan.unplaced.size
    assert_everyone_once(plan, people)
  end

  test "whatever the hotel and the people, genders never mix mid-hallway and nobody is left out while another arrangement would fit them" do
    random = Random.new(20_270_110)
    80.times do |round|
      Hallway.destroy_all
      hotel(*Array.new(random.rand(1..3)) { Array.new(random.rand(1..2)) { [ 2, 4, 4, 5, 5, 8 ].sample(random: random) } })
      Hallway.ordered.each { |hallway| hallway.update!(gender: [ nil, nil, "M", "H" ].sample(random: random)) }
      Room.order(:number).each { |room| room.update!(purpose: %w[auto auto auto auto comite_logistica coordinacion matrimonio_area].sample(random: random)) }
      people = Participant.genders.keys.flat_map do |gender|
        people_of("joven", gender, [ 0, *2..14 ].sample(random: random)) + people_of("logistica", gender, random.rand(0..5)) +
          STAFF.flat_map { |rol| people_of(rol, gender, random.rand(0..2)) }
      end
      next if people.empty?

      plan = plan_for(people, seed: round)
      label = "vuelta #{round}: #{usable_rooms.map { |room| [ room.capacity, room.purpose ] }} #{people.map { |person| [ person.rol, person.gender ] }.tally}"
      assert_sound(plan, people, label)
      assert_genders_apart(plan, label)
      assert_equal unstaffed_borders(plan).sort, plan.warnings.filter_map { |warning| warning[/\AEl pasillo (\S+) es mixto/, 1] }.sort, label
      assert_equal fewest_missing(people), missing(plan.unplaced.map(&:first)), label
    end
  end

  private
    def missing(people)
      jovenes, staff = people.partition(&:joven?)
      logistics, others = staff.partition(&:logistica?)
      [ jovenes.size, others.size, logistics.size ]
    end

    def fewest_missing(people)
      groups = people.group_by { |person| [ person.joven?, person.gender ] }
      need = [ [ true, "M" ], [ true, "H" ], [ false, "M" ], [ false, "H" ] ].map { |key| groups.fetch(key, []) }
      logistics = need.map { |group| group.count(&:logistica?) }
      options = gender_layouts.flat_map do |genders, only_staff|
        genders.reduce([ [ 0, 0, 0, 0 ] ]) do |totals, (room, gender)|
          own = gender == "M" ? [ 0, 2 ] : [ 1, 3 ]
          if only_staff.include?(room)
            roles = room.purpose_coordinacion? ? RoomPlanner::COORDINATION_ROLES : RoomPlanner::LOGISTICS_ROLES
            next totals if people.none? { |person| person.gender == gender && roles.include?(person.rol) }

            own = own.last(1)
          end
          totals.flat_map { |beds| own.map { |index| beds.dup.tap { |copy| copy[index] += room.capacity } } }.uniq
        end
      end.uniq
      unstaffed = ->(beds) { [ 2, 3 ].count { |index| beds[index].zero? && need[index].size > logistics[index] } }
      options.group_by(&unstaffed).min.last.map do |beds|
        short = beds.each_with_index.map { |count, index| [ need[index].size - count, 0 ].max }
        left_logistics = [ 2, 3 ].sum { |index| [ short[index], logistics[index] ].min }
        [ short[0] + short[1], short[2] + short[3] - left_logistics, left_logistics ]
      end.min
    end

    def gender_layouts
      halls = Hallway.ordered.includes(:rooms).map { |hall| [ hall, hall.rooms.select { |room| usable_rooms.include?(room) } ] }.reject { |_, rooms| rooms.empty? }
      reserved = halls.select { |hall, rooms| hall.gender.nil? && rooms.none?(&:purpose_auto?) }
      apart = (0..reserved.size).flat_map { |count| reserved.combination(count).to_a }
      apart.flat_map do |free|
        given = halls.select { |hall, _| hall.gender } + free
        layouts = given.reduce(splits((halls - given).flat_map(&:last))) do |found, (_, rooms)|
          found.product(splits(rooms)).map { |one, other| one.merge(other) }
        end
        layouts.map { |genders| [ genders, free.flat_map(&:last) ] }
      end
    end

    def splits(rooms)
      return [ {} ] if rooms.empty?

      [ %w[M H], %w[H M] ].flat_map { |first, second| (1..rooms.size).map { |cut| rooms.each_with_index.to_h { |room, index| [ room, index < cut ? first : second ] } } }
    end

    def assert_genders_apart(plan, label = nil)
      sequences = Hallway.ordered.includes(:rooms).map { |hall| hall.rooms.filter_map { |room| plan.slot_for(room)&.gender }.chunk_while { |one, other| one == other }.map(&:first) }
      assert sequences.all? { |genders| genders.size <= 2 }, "un género en medio del otro: #{sequences} #{label}"
      sequences.flatten.chunk_while { |one, other| one == other }.count - 1
    end

    def borders(plan)
      Hallway.ordered.includes(:rooms).flat_map do |hall|
        hall.rooms.filter_map { |room| plan.slot_for(room) }.select(&:gender).each_cons(2).reject { |one, other| one.gender == other.gender }
      end
    end

    def unstaffed_borders(plan)
      borders(plan).select { |pair| pair.all? { |slot| slot.kind == :jovenes } }.map { |pair| pair.first.hallway.name }
    end

    def assert_sound(plan, people, label)
      assert_everyone_once(plan, people)
      plan.slots.each_value do |slot|
        assert slot.occupants.size.between?(1, slot.room.capacity), label
        assert_equal 1, slot.occupants.map { |person| [ person.joven?, person.gender ] }.uniq.size, label
        assert_not slot.room.purpose_matrimonio_area?, label
      end
    end

    def assert_everyone_once(plan, people)
      seen = plan.slots.values.flat_map(&:occupants) + plan.unplaced.map(&:first) + plan.kept_outside
      assert_equal people.map(&:id).sort, seen.map(&:id).sort, "cada persona aparece una sola vez: con cuarto o sin cama"
    end

    def usable_rooms = Room.all.reject { |room| room.purpose_fuera_de_uso? || room.purpose_matrimonio_area? }

    def plan_for(people, seed: 1) = RoomPlanner.new(seed: seed, people: people, rules: [], conditions: []).call

    def hotel(*hallways)
      hallways.each_with_index do |capacities, index|
        hallway = Hallway.create!(name: "P#{index + 1}", position: index + 1)
        capacities.each_with_index { |capacity, at| hallway.rooms.create!(number: "#{index + 1}0#{at + 1}", capacity: capacity, position: at + 1) }
      end
    end

    def load_hotel(logistics_purpose)
      Hallway.destroy_all
      Hallway.load_layout!
      { "048" => :direccion, "049" => :logistica, %w[050 051 052 053] => :matrimonio_area, %w[195 196] => logistics_purpose }.each do |numbers, purpose|
        Room.where(number: numbers).update_all(purpose: Room.purposes[purpose])
      end
    end

    def event(girls:, boys:, women:, men:, logistics_women:, logistics_men:)
      people_of("joven", "M", girls) + people_of("joven", "H", boys) + people_of("consejero", "M", women) + people_of("consejero", "H", men) +
        people_of("logistica", "M", logistics_women) + people_of("logistica", "H", logistics_men) +
        %w[M H].flat_map do |gender|
          { "director" => 1, "director_logistica" => 1, "coordinador" => 1, "auxiliar" => 3, "consejero_asistente" => 2 }
            .flat_map { |rol, count| people_of(rol, gender, count) }
        end
    end

    def people_of(rol, gender, count)
      Array.new(count) do |index|
        company = @companies[index % @companies.size] if %w[joven consejero].include?(rol)
        Participant.new(id: SecureRandom.uuid, first_name: "#{rol}#{index}", last_name: "Prueba", age: 15, gender: gender, rol: rol, company: company)
      end
    end
end
