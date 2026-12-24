require "test_helper"

class RoomRulesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 3)
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
    Hallway.create!(name: "A2", position: 2, new_rooms: "021-024", new_rooms_capacity: 4)
    @ana, @bea = person("Ana", "joven", "M", room: "018"), person("Bea", "joven", "M", room: "018")
    @pedro = person("Pedro", "joven", "H", room: "021")
    @director = person("Dir", "director", "H")
  end

  test "only the system admin opens the rules, and nothing about them reaches the history" do
    sign_in_as account(@director)
    get room_rules_path
    assert_response :not_found
    post room_rules_path, params: { room_rule: { participant_id: @ana.id, other_id: @bea.id, kind: "separados" } }
    assert_response :not_found
    assert_equal 0, RoomRule.count

    sign_in_as users(:one)
    get rooms_path
    assert_no_match(/cuartos\/reglas|Reglas especiales/, response.body, "solo se entra por la dirección")
    assert_no_difference -> { AuditLog.count } do
      post room_rules_path, params: { room_rule: { participant_id: @ana.id, other_id: @bea.id, kind: "separados", note: "Primas" } }
      assert_redirected_to room_rules_path
      delete room_rule_path(RoomRule.last)
      post room_rules_path, params: { room_rule: { participant_id: @ana.id, other_id: @bea.id, kind: "separados" } }
    end

    get room_rules_path
    assert_select "[data-room-rule='2']", text: /Ana Prueba y Bea Prueba no pueden quedar en el mismo cuarto/
    assert_select "[data-room-rule='2'] [data-rule-status=no_cumple]"
  end

  test "sharing a room is refused between a woman and a man, near is not" do
    sign_in_as users(:one)

    post room_rules_path, params: { room_rule: { participant_id: @ana.id, other_id: @pedro.id, kind: "juntos" } }
    assert_response :unprocessable_entity
    assert_select "[data-rule-errors]", text: /mismo género/

    post room_rules_path, params: { room_rule: { participant_id: @pedro.id, other_id: @ana.id, kind: "cerca" } }
    assert_redirected_to room_rules_path
    assert_equal 1, RoomRule.cerca.count
  end

  test "a rule that can't be met shows only its number, and only to the system admin" do
    RoomRule.create!(participant: @ana, other: @pedro, kind: :cerca)
    rule = RoomRule.create!(participant: @ana, other: @bea, kind: :juntos)
    contrary = RoomRule.new(participant: @bea, other: @ana, kind: :separados)
    assert_not contrary.valid?
    assert_includes contrary.errors[:base], "Contradice la regla n.º #{rule.number}"
    contrary.save!(validate: false)

    sign_in_as users(:one)
    get room_plan_path
    assert_select "[data-broken-rules]", text: /No se pudo cumplir la regla n.º/
    assert_select "[data-broken-rules]", text: /Ana|Bea|Pedro/, count: 0
    assert_select "[data-broken-rules] a", 0

    sign_in_as account(@director)
    get room_plan_path
    assert_response :success
    assert_select "[data-broken-rules]", 0
    assert_no_match(/regla/i, response.body.scan(/data-plan-warnings.*?<\/section>/m).join)
  end

  test "changing the rules changes the fingerprint, so an older preview isn't applied" do
    before = RoomPlanner.fingerprint
    RoomRule.create!(participant: @ana, other: @bea, kind: :separados)
    assert_not_equal before, RoomPlanner.fingerprint
  end

  private
    def person(name, rol, gender, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30, stake: "bello_horizonte",
                          ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, company: @company, **attrs)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
