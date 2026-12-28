require "test_helper"

class RoomConditionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 3)
    @hall_a = Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
    @hall_b = Hallway.create!(name: "A2", position: 2, new_rooms: "021-024", new_rooms_capacity: 4)
    @ana, @bea = person("Ana", "joven", "M", room: "018"), person("Bea", "joven", "M", room: "018")
    @pedro = person("Pedro", "joven", "H", room: "021")
    @director = person("Dir", "director", "H")
    @counselor = person("Cons", "consejero", "M")
  end

  test "only whoever orders the rooms opens the rules" do
    sign_in_as account(@counselor)
    get room_conditions_path
    assert_redirected_to rooms_path
    post room_conditions_path, params: { room_condition: hallway_rule(@hall_b) }
    assert_equal 0, RoomCondition.count

    sign_in_as account(@director)
    get room_conditions_path
    assert_response :success
    assert_select "[data-new-room-condition] [data-condition-section=who] [data-condition-lines-target=list] [data-condition-line]", 1
  end

  test "a rule is built from filter lines, logged, and shows how many meet it today" do
    sign_in_as account(@director)
    assert_difference -> { AuditLog.where(category: "cuartos").count } do
      post room_conditions_path, params: { room_condition: hallway_rule(@hall_a) }
    end
    assert_redirected_to room_conditions_path
    condition = RoomCondition.sole
    assert_equal [ { "field" => "pasillo", "op" => "es_uno_de", "values" => [ @hall_a.id ] } ], condition.place
    assert_match "Agregó la regla de ordenamiento n.º 1", AuditLog.last.summary

    get room_conditions_path
    assert_select "[data-room-condition='1']", text: /Jóvenes de 14 años o más deben quedar en el pasillo A1/
    assert_select "[data-room-condition='1'] [data-condition-status=no_cumple]", text: /cumplen 2 de 3/
  end

  test "a rule that clashes is only saved after saying so" do
    sign_in_as account(@director)
    params = hallway_rule(@hall_a).deep_merge(place: { "1" => { field: "capacidad", op: "menor", value: "2" } })

    post room_conditions_path, params: { room_condition: params }
    assert_response :unprocessable_entity
    assert_select "[data-condition-warnings]", text: /Ningún cuarto del hotel queda permitido/
    assert_equal 0, RoomCondition.count

    post room_conditions_path, params: { room_condition: params, confirmar: "1" }
    assert_redirected_to room_conditions_path
    assert_equal 1, RoomCondition.count
  end

  test "an incomplete line is explained, not saved" do
    sign_in_as account(@director)
    post room_conditions_path, params: { room_condition: hallway_rule(@hall_a).merge(who: { "0" => { field: "edad", op: "entre", value: "17", value2: "14" } }) }
    assert_response :unprocessable_entity
    assert_select "[data-condition-errors]", text: /rango imposible/
  end

  test "a paused rule stays out of the plan, and the preview says who misses an active one" do
    condition = RoomCondition.create!(kind: :lugar, strength: :preferencia, who: [ RoomCondition::JOVENES_LINE ],
                                      place: [ { "field" => "cuarto", "op" => "es_uno_de", "value" => "024" } ])
    sign_in_as account(@director)

    get room_plan_path
    assert_select "[data-condition-result='#{condition.number}'] [data-condition-status=no_cumple]"
    assert_select "[data-condition-result='#{condition.number}'] [data-condition-misses] a", minimum: 1

    patch room_condition_path(condition), params: { activa: "0" }
    assert_not condition.reload.active?
    get room_plan_path
    assert_select "[data-condition-results]", 0

    delete room_condition_path(condition)
    assert_equal 0, RoomCondition.count
  end

  test "a new or paused rule changes the fingerprint" do
    before = RoomPlanner.fingerprint
    condition = RoomCondition.create!(kind: :roles, who: [], settings: { "roles" => [ "logistica" ], "scope" => "cuarto" })
    after = RoomPlanner.fingerprint
    assert_not_equal before, after
    condition.update!(active: false)
    assert_equal before, RoomPlanner.fingerprint
  end

  private
    def hallway_rule(hall)
      { kind: "lugar", strength: "obligatoria", negated: "false",
        who: { "0" => { field: "rol", op: "es_uno_de", values: [ "joven" ] }, "1" => { field: "edad", op: "desde", value: "14" } },
        place: { "0" => { field: "pasillo", op: "es_uno_de", values: [ hall.id ] } } }
    end

    def person(name, rol, gender, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30, stake: "bello_horizonte",
                          ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, company: @company, **attrs)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
