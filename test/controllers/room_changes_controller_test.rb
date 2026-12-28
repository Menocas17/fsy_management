require "test_helper"

class RoomChangesControllerTest < ActionDispatch::IntegrationTest
  FRAME = { "Turbo-Frame" => "room_change" }.freeze
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  setup do
    @company = Company.create!(number: 7, name: "Los Faros")
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 2)
    @ana, @berta = %w[Ana Berta].map { |name| person(name, "joven", "M", company: @company, room: "018") }
    @carla, @diana = %w[Carla Diana].map { |name| person(name, "joven", "M", company: @company, room: "019") }
    @eva = person("Eva", "joven", "M", company: @company)
    @counselor = person("Clara", "consejero", "M", room: "017")
    @logistics = person("Lore", "director_logistica", "M")
  end

  test "only whoever orders the rooms sees the button and changes a room" do
    sign_in_as account(@counselor)
    [ room_path("018"), rooms_path, participant_path(@ana) ].each do |path|
      get path
      assert_response :success
      assert_select "[data-room-change-open], [data-room-change-dialog]", 0
    end

    get room_change_path(@ana), headers: FRAME
    assert_redirected_to rooms_path
    post room_change_path(@ana), params: { cuarto: "019", desde: "018", con: @carla.id }
    assert_equal "018", @ana.reload.room
  end

  test "the button is on the ficha, the room, the map and the list without room" do
    sign_in_as account(@logistics)

    get participant_path(@ana)
    assert_select "[data-room-change-open='#{@ana.id}'][data-turbo-frame=room_change]"
    assert_select "dialog[data-room-change-dialog] turbo-frame#room_change"
    get room_path("018")
    assert_select "[data-room-change-open]", 2
    get room_map_room_path("018"), headers: { "Turbo-Frame" => "room_map_detail" }
    assert_select "[data-map-occupants] [data-room-change-open]", 2
    get rooms_path
    assert_select "[data-without-room-person='#{@eva.id}'] [data-room-change-open]", text: /Asignar/
  end

  test "the panel searches rooms and people, with Mover or Intercambiar" do
    sign_in_as account(@logistics)

    get room_change_path(@eva)
    assert_redirected_to rooms_path
    get room_change_path(@eva), headers: FRAME
    assert_select "turbo-frame#room_change [data-room-change-current]", text: /Sin cuarto/

    get room_change_path(@ana, q: "01"), headers: FRAME
    assert_select "[data-room-option='018']", 0, "su propio cuarto no sale"
    assert_select "[data-room-option='017'] button", text: /Mover/
    assert_select "[data-room-option='019']", text: /Lleno/
    assert_select "[data-room-option='019'] button", text: /Intercambiar/, count: 2

    get room_change_path(@ana, q: "carla"), headers: FRAME
    assert_select "[data-person-option='#{@carla.id}']", text: /Cuarto 019 · lleno/
    get room_change_path(@ana, q: "zzz"), headers: FRAME
    assert_select "[data-room-change-empty]"
  end

  test "a clean swap is done at once, refreshes the page and stays in Historial" do
    sign_in_as account(@logistics)

    assert_difference -> { AuditLog.where(category: "cuartos").count } do
      post room_change_path(@ana), params: { cuarto: "019", desde: "018", con: @carla.id }, headers: STREAM
    end
    assert_response :success
    assert_select "turbo-stream[action=refresh]"
    assert_equal [ "019", "018" ], [ @ana.reload.room, @carla.reload.room ]
    assert_equal "Intercambió a Ana Prueba (cuarto 018) con Carla Prueba (cuarto 019)", AuditLog.last.summary
    get rooms_path
    assert_match "Ana Prueba pasó al cuarto 019 y Carla Prueba al 018.", response.body
  end

  test "with warnings nothing moves until the explicit permission" do
    sign_in_as account(@logistics)
    params = { cuarto: "020", desde: "018" }

    assert_no_difference -> { AuditLog.count } do
      post room_change_path(@ana), params: params, headers: STREAM.merge(FRAME)
    end
    assert_response :unprocessable_entity
    assert_select "[data-room-change-alert]", 2
    assert_select "input[type=checkbox][name=permiso][required]"
    digest = css_select("input[name=huella]").first["value"]

    post room_change_path(@ana), params: params.merge(huella: digest), headers: STREAM.merge(FRAME)
    assert_response :unprocessable_entity
    assert_equal "018", @ana.reload.room

    post room_change_path(@ana), params: params.merge(huella: digest, permiso: "1"), headers: STREAM.merge(FRAME)
    assert_response :success
    assert_equal "020", @ana.reload.room
  end

  test "a room that filled up meanwhile offers the swap" do
    sign_in_as account(@logistics)

    post room_change_path(@eva), params: { cuarto: "018" }, headers: STREAM.merge(FRAME)
    assert_response :unprocessable_entity
    assert_select "[data-room-change-message]", text: /se acaba de llenar/
    assert_select "[data-room-option='018'] button", text: /Intercambiar/, count: 2
    assert_nil @eva.reload.room
  end

  test "a room held for an area couple shows full, without buttons" do
    Room.find_by!(number: "020").update!(purpose: :matrimonio_area)
    sign_in_as account(@logistics)

    get room_change_path(@ana, q: "020"), headers: FRAME
    assert_select "[data-room-option='020']", text: /Lleno · no se toca · Matrimonio área/
    assert_select "[data-room-option='020'] button", 0
    post room_change_path(@ana), params: { cuarto: "020", desde: "018" }, headers: STREAM.merge(FRAME)
    assert_response :unprocessable_entity
    assert_select "[data-room-change-message]", text: /020 es de «Matrimonio área»/
    assert_equal "018", @ana.reload.room

    Room.find_by!(number: "018").update!(purpose: :matrimonio_area)
    get room_change_path(@ana, q: "Carla"), headers: FRAME
    assert_select "[data-person-option='#{@carla.id}'] button", 0
  end

  test "only the superadmin learns of a special rule, by its number" do
    rule = RoomRule.create!(participant: @ana, other: @diana, kind: :separados)
    params = { cuarto: "019", desde: "018", con: @carla.id }

    sign_in_as users(:one)
    post room_change_path(@ana), params: params, headers: STREAM.merge(FRAME)
    assert_response :unprocessable_entity
    assert_select "[data-room-change-special-rule='#{rule.number}']", text: "No se cumple la regla especial n.º #{rule.number}"
    digest = css_select("input[name=huella]").first["value"]
    post room_change_path(@ana), params: params.merge(huella: digest, permiso: "1"), headers: STREAM.merge(FRAME)
    assert_no_match(/regla|permiso/, AuditLog.last.summary)
    sign_out

    @ana.update_columns(room: "018")
    @carla.update_columns(room: "019")
    sign_in_as account(@logistics)
    post room_change_path(@ana), params: params, headers: STREAM.merge(FRAME)
    assert_response :success
    assert_equal "019", @ana.reload.room
  end

  test "the logistics director works in Cuartos with everything closed, without company numbers nor links to jóvenes" do
    CompanyReveal.close_jovenes!
    CompanyReveal.close!
    sign_in_as account(@logistics)

    get dashboard_path
    assert_select "nav a[href='#{rooms_path}']", text: /Cuartos/
    [ [ rooms_path, {} ], [ room_path("018"), {} ], [ room_map_room_path("018"), { "Turbo-Frame" => "room_map_detail" } ],
      [ room_change_path(@eva, q: "018"), FRAME ] ].each do |path, headers|
      get path, headers: headers
      assert_response :success, path
      assert_no_match(/Los Faros|Compañía 7|companias\/7/, response.body, path)
      assert_select "a[href^='#{participant_path(@ana)}'], a[href^='#{participant_path(@eva)}']", 0
    end
    get room_map_path
    assert_select "polygon[data-room='018'][data-state=M]"
    assert_no_match(/Compañía 7/, response.body)

    post room_change_path(@ana), params: { cuarto: "019", desde: "018", con: @carla.id }, headers: STREAM
    assert_equal "019", @ana.reload.room
  end

  test "with the jóvenes closed the counselor still can't open Cuartos" do
    CompanyReveal.close_jovenes!
    sign_in_as account(@counselor)

    get rooms_path
    assert_redirected_to my_company_path
  end

  private
    def person(name, rol, gender, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30, stake: "bello_horizonte",
                          ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, **attrs)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
