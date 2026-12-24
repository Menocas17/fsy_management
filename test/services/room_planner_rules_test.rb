require "test_helper"

class RoomPlannerRulesTest < ActiveSupport::TestCase
  Rule = RoomPlanner::Rule

  setup do
    @companies = (1..3).map { |number| Company.create!(number: number) }
    { "A" => "01-08", "B" => "09-16" }.each_with_index do |(name, numbers), index|
      Hallway.create!(name: name, position: index + 1, new_rooms: numbers, new_rooms_capacity: 4)
    end
    @women = @companies.flat_map { |company| Array.new(4) { |i| person("M#{company.number}#{i}", "joven", "M", company) } }
    @men = @companies.flat_map { |company| Array.new(4) { |i| person("H#{company.number}#{i}", "joven", "H", company) } }
    @counselors = [ person("CM", "consejero", "M", @companies[0]), person("CH", "consejero", "H", @companies[0]) ]
    @people = @women + @men + @counselors
  end

  test "two who may not share a room end up apart, everything else still holds" do
    a, b = @women[0], @women[1]
    assert_same_room_without_rules(a, b)

    plan = plan_with(Rule.new(1, "separados", a.id, b.id))
    assert_not_equal room_of(plan, a), room_of(plan, b)
    assert_empty plan.broken_rules
    assert_sound(plan)
  end

  test "two who must share a room end up together, even from different companies" do
    a, b = @women[0], @women[11]
    plan = plan_with(Rule.new(2, "juntos", a.id, b.id))
    assert_equal room_of(plan, a), room_of(plan, b)
    assert_empty plan.broken_rules
    assert_sound(plan)
  end

  test "someone who must be near another lands within a few rooms" do
    a, b = @women[0], @women[11]
    plan = plan_with(Rule.new(3, "cerca", a.id, b.id))
    first, second = [ a, b ].map { |person| Room.find_by!(number: room_of(plan, person)) }
    assert first.hallway_id == second.hallway_id && (first.position - second.position).abs <= RoomRule::NEAR_IN_HALLWAY
    assert_empty plan.broken_rules
  end

  test "a rule that can't be met is only reported by its number, and the plan is still made" do
    plan = plan_with(Rule.new(7, "juntos", @women[0].id, @men[0].id))
    assert_equal [ 7 ], plan.broken_rules
    assert_equal @people.size, plan.placed_count
    assert_sound(plan)
  end

  test "the same seed and rules always give the same plan" do
    rule = Rule.new(1, "separados", @women[0].id, @women[1].id)
    assert_equal plan_with(rule).assignments, plan_with(rule).assignments
  end

  private
    def plan_with(*rules) = RoomPlanner.new(seed: 5, people: @people, rules: rules).call
    def room_of(plan, person) = plan.assignments[person.id]

    def assert_same_room_without_rules(a, b)
      plan = RoomPlanner.new(seed: 5, people: @people, rules: []).call
      assert_equal room_of(plan, a), room_of(plan, b), "sin reglas comparten cuarto: la prueba tiene sentido"
    end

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
                      ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, company: company, company_id: company.id)
    end
end
