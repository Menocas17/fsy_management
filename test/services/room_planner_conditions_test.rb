require "test_helper"

class RoomPlannerConditionsTest < ActiveSupport::TestCase
  setup do
    @companies = (1..3).map { |number| Company.create!(number: number) }
    { "A" => "01-08", "B" => "09-16" }.each_with_index do |(name, numbers), index|
      Hallway.create!(name: name, position: index + 1, new_rooms: numbers, new_rooms_capacity: 4)
    end
    @women = @companies.flat_map { |company| Array.new(4) { |i| person("M#{company.number}#{i}", "joven", "M", company) } }
    @men = @companies.flat_map { |company| Array.new(4) { |i| person("H#{company.number}#{i}", "joven", "H", company) } }
    @counselors = [ person("CM", "consejero", "M", @companies[0]), person("CH", "consejero", "H", @companies[0]) ]
    @people = @women + @men + @counselors
    @older = @women.values_at(0, 4, 8).each { |joven| joven.age = 17 }
  end

  test "an obligatory rule wins over keeping the companies together, nobody alone" do
    assert_not @older.all? { |joven| first_rooms?(plan_with, joven) }, "sin la regla no quedan al inicio: la prueba tiene sentido"

    plan = plan_with(front_rule(:obligatoria))
    assert @older.all? { |joven| first_rooms?(plan, joven) }
    result = plan.condition_results.sole
    assert result.met?
    assert_equal 3, result.applicable
    assert plan.mixed_rooms.positive?, "para cumplirla tuvo que mezclar compañías"
    assert_sound(plan)
  end

  test "a preference gives way before mixing companies, and says who misses it" do
    plan = plan_with(front_rule(:preferencia))
    result = plan.condition_results.sole
    assert_not result.met?
    assert_equal 1, result.misses.size
    assert_includes @older, result.misses.sole.person
    assert result.misses.sole.room_number
    assert_equal 0, plan.mixed_rooms
  end

  test "two roles that may not share a room end up apart" do
    logistics = [ person("LM1", "logistica", "M", nil), person("LM2", "logistica", "M", nil) ]
    @people += logistics
    assert shares?(plan_with, logistics.first, @counselors.first), "sin la regla comparten cuarto: la prueba tiene sentido"

    rule = RoomCondition.new(number: 4, kind: :roles, strength: :obligatoria, who: [ line("rol", [ "logistica" ]) ],
                             settings: { "roles" => [ "consejero" ], "scope" => "cuarto" })
    plan = plan_with(rule)
    logistics.each { |member| assert_not shares?(plan, member, @counselors.first) }
    assert plan.condition_results.sole.met?
    assert_sound(plan)
  end

  test "at most N of the same ward in a room" do
    @women.first(4).each { |joven| joven.ward = "ducuali" }
    rule = RoomCondition.new(number: 5, kind: :grupo, strength: :obligatoria, who: [ line("rol", [ "joven" ]) ],
                             settings: { "field" => "barrio", "max" => "2" })
    plan = plan_with(rule)
    plan.slots.each_value do |slot|
      assert slot.occupants.count { |person| person.ward == "ducuali" } <= 2
      assert slot.occupants.select(&:joven?).group_by(&:ward).values.all? { |group| group.size <= 2 } if slot.kind == :jovenes && slot.occupants.size <= 2
    end
    assert_sound(plan)
  end

  test "with 2-bed rooms and too few beds, the rule is met, staff keep the small rooms and only logistics is left out" do
    Hallway.create!(name: "S", position: 3, new_rooms: "20-21", new_rooms_capacity: 2)
    Room.where(number: %w[05 06 07 08 13 14 15 16]).update_all(purpose: Room.purposes[:fuera_de_uso])
    @people += %w[M H].flat_map { |gender| %w[coordinador auxiliar].map { |rol| person("#{rol}#{gender}", rol, gender, nil) } }
    @people += Array.new(8) { |index| person("L#{index}", "logistica", %w[M H][index % 2], nil) }

    plan = plan_with(front_rule(:obligatoria))

    assert plan.condition_results.sole.met?
    assert_equal [ "logistica" ], plan.unplaced.map { |left, _| left.rol }.uniq
    small = plan.slots.values.select { |slot| slot.room.capacity == 2 }
    assert_equal [ %w[auxiliar coordinador] ] * 2, small.map { |slot| slot.occupants.map(&:rol).sort }
    assert_sound(plan)
  end

  test "a preference doesn't hand the small rooms to someone further down the priority" do
    Hallway.create!(name: "S", position: 3, new_rooms: "20", new_rooms_capacity: 2)
    @people += [ person("CoM", "coordinador", "M", nil), person("AuM", "auxiliar", "M", nil) ]
    @people += Array.new(2) { |index| person("L#{index}", "logistica", "M", nil) }
    rule = RoomCondition.new(number: 7, kind: :roles, strength: :preferencia, who: [ line("rol", [ "logistica" ]) ],
                             settings: { "roles" => [ "consejero" ], "scope" => "cuarto" })

    small = plan_with(rule).slots.values.find { |slot| slot.room.number == "20" }

    assert_equal %w[auxiliar coordinador], small.occupants.map(&:rol).sort
  end

  test "with the staff keeping their rooms a staff rule doesn't apply" do
    @counselors.first.room = "01"
    @counselors.last.room = "09"
    rule = RoomCondition.new(number: 6, kind: :roles, strength: :obligatoria, who: [ line("rol", [ "consejero" ]) ],
                             settings: { "roles" => [ "logistica" ], "scope" => "cuarto" })
    plan = RoomPlanner.new(seed: 5, people: @people, rules: [], conditions: [ rule ], keep_staff: true).call
    assert plan.condition_results.sole.skipped?
  end

  private
    def plan_with(*conditions) = RoomPlanner.new(seed: 5, people: @people, rules: [], conditions: conditions).call
    def room_of(plan, person) = plan.assignments[person.id]
    def shares?(plan, a, b) = room_of(plan, a) == room_of(plan, b)

    def first_rooms?(plan, person)
      Room.find_by!(number: room_of(plan, person)).then { |room| room.hallway.rooms.index(room) < 3 }
    end

    def front_rule(strength)
      RoomCondition.new(number: 1, kind: :lugar, strength: strength,
                        who: [ line("rol", [ "joven" ]), { "field" => "edad", "op" => "desde", "value" => "17" } ],
                        place: [ { "field" => "posicion", "op" => "hasta", "value" => "3" } ]).tap(&:validate)
    end

    def line(field, values) = { "field" => field, "op" => "es_uno_de", "values" => values }

    def assert_sound(plan)
      plan.slots.each_value do |slot|
        assert slot.occupants.size <= slot.room.capacity
        assert_equal [ slot.gender ], slot.occupants.map(&:gender).uniq
        if slot.kind == :jovenes
          assert slot.occupants.all?(&:joven?)
          assert slot.occupants.size >= 2, "un joven solo en el #{slot.room.number}"
        end
      end
    end

    def person(name, rol, gender, company)
      Participant.new(id: SecureRandom.uuid, first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30, stake: "bello_horizonte",
                      ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, company: company, company_id: company&.id)
    end
end
