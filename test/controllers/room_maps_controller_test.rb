require "test_helper"

class RoomMapsControllerTest < ActionDispatch::IntegrationTest
  FRAME = { "Turbo-Frame" => "room_map_detail" }.freeze

  setup do
    @company = Company.create!(number: 7)
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
    Hallway.create!(name: "C3", position: 2, new_rooms: "164-165", new_rooms_capacity: 4)
    Hallway.create!(name: "Anexo", position: 3, new_rooms: "300", new_rooms_capacity: 2)
    @girls = %w[Ana Berta].map { |name| person(name, "joven", "M", company: @company, room: "018") }
    @boy = person("Pedro", "joven", "H", company: @company, room: "020")
    @counselor = person("Carla", "consejero", "M")
  end

  test "the staff sees the hotel plan with each room painted like on the board" do
    sign_in_as account(@counselor)

    get room_map_path
    assert_response :success
    assert_select "polygon[data-room='018'][data-state=M][data-hallway=A1]"
    assert_select "polygon[data-room='020'][data-state=H]"
    assert_select "polygon[data-room='017'][data-state=empty]"
    assert_select "polygon[data-room='107'][data-state=unused]", 1, "en el plano pero no en el hotel configurado"
    assert_select "polygon[data-state=pending]", HotelMap.current.blocks.size
    assert_select "[data-hotel-map-target=pin][hidden]"
    assert_select "polygon[data-room='165'][data-hallway=C3]"
    assert_select "[data-hotel-unmapped]", text: /300/
    assert_select "[data-hotel-places] button", HotelMap.current.places.size
    assert_select "[data-rooms-view=mapa][aria-current=page]"
  end

  test "each room carries the symbol of who sleeps there, explained in the legend" do
    @counselor.update!(room: "164")
    Room.find_by!(number: "165").update!(purpose: :fuera_de_uso)
    sign_in_as account(@counselor)

    get room_map_path
    assert_select "use[data-symbol-room='164'][data-room-symbol=shield-user]"
    assert_select "use[data-symbol-room='020'][data-room-symbol=triangle-alert]", 1, "un joven solo se marca para revisar"
    assert_select "use[data-symbol-room='165'][data-room-symbol=ban]"
    assert_select "use[data-symbol-room='018']", 0, "un cuarto de jóvenes no lleva símbolo"
    assert_select "[data-map-legend-symbol=shield-user]", text: "Consejeros"
    assert_select "[data-map-legend-symbol=boxes]", 0
  end

  test "the map shows only the plan, the search and the color legend" do
    sign_in_as account(@counselor)

    get room_map_path
    assert_select "[data-hotel-map-target=search]"
    assert_select "[data-map-legend-state]", minimum: 4
    assert_select "[data-map-legend]", text: /\d/, count: 0
    assert_select "[data-mode], [data-map-background], [data-hotel-map-summary], svg image", 0
  end

  test "the filter offers the companies with a joven in a room and the roles that sleep in one" do
    Company.create!(number: 8)
    @counselor.update!(room: "164")
    sign_in_as account(@counselor)

    get room_map_path(filtro: "compania-7")
    assert_select "[data-hotel-map-target=filterCompany]"
    assert_equal [ "", "rol-consejero", "rol-joven" ], css_select("[data-hotel-map-target=filterRole] option").map { |option| option["value"] }.sort
    assert_select "polygon[data-room='018'][data-filters='compania-7 rol-joven']"
    assert_select "polygon[data-room='164'][data-filters='rol-consejero']"
    assert_select "polygon[data-room='017'][data-filters]", 0
    assert_select "[data-hotel-map-filter-value='compania-7']"

    get room_map_path(filtro: "compania-8")
    assert_select "[data-hotel-map-filter-value='']"
  end

  test "with the jóvenes closed the counselor still opens the map, but only the plan: no colors, occupants nor people" do
    CompanyReveal.open!
    CompanyReveal.close_jovenes!
    sign_in_as account(@counselor)

    get room_map_path(cuarto: "018", persona: @girls.first.id)
    assert_response :success
    assert_select "polygon[data-room='018'][data-state=empty]"
    assert_select "polygon[data-room='020'][data-state=empty]"
    assert_select "polygon[data-state=M], polygon[data-state=H], polygon[data-state=staff]", 0
    assert_select "[data-map-legend-state]", text: /Mujeres|Hombres|Staff/, count: 0
    assert_select "[data-map-plan-only]"
    assert_select "[data-rooms-view]", 0, "Resumen sigue cerrado: sin el selector"
    assert_select "[data-map-detail='018']", text: /4 camas/
    assert_select "[data-map-detail='018'] [data-map-plan-only-note]", text: /no tienes acceso/
    assert_select "[data-map-occupants], [data-map-occupant]", 0
    assert_select "[data-map-filter-open], [data-filters]", 0
    assert_no_match(/Ana Prueba|Berta Prueba|Compañía 7/, response.body)

    get room_map_room_path("020"), headers: FRAME
    assert_select "[data-map-detail='020'] [data-map-plan-only-note]"
    assert_no_match(/Pedro Prueba/, response.body)

    get room_map_search_path(q: "Ana")
    assert_select "[data-map-results-locked]", text: /no tienes acceso/
    assert_no_match(/Ana Prueba/, response.body)
    get room_map_search_path(q: "018")
    assert_select "[data-map-results] li", 1

    CompanyReveal.close!
    get room_map_path
    assert_response :success
    assert_select "[data-map-plan-only]"
  end

  test "?cuarto= opens the map on that room with the pin and its detail" do
    sign_in_as account(@counselor)

    get room_map_path(cuarto: "018", persona: @girls.first.id)
    assert_select "[data-hotel-map-target=pin]:not([hidden])"
    assert_select "polygon[data-room='018'].is-selected"
    assert_select "[data-hotel-map-target=panel][data-open]"
    assert_select "[data-map-detail='018'] [data-map-occupants] li", 2
    assert_select "[data-map-occupant]", text: /Ana Prueba.*Duerme aquí/m

    get room_map_path(cuarto: "999")
    assert_select "[data-hotel-map-target=pin][hidden]"
    assert_select "[data-map-detail-empty]"
  end

  test "tapping a room loads its detail into the frame, whatever it is" do
    sign_in_as account(@counselor)

    get room_map_room_path("020"), headers: FRAME
    assert_response :success
    assert_select "turbo-frame#room_map_detail [data-map-detail='020']", text: /Pedro Prueba/

    get room_map_room_path("107"), headers: FRAME
    assert_select "[data-map-detail='107']", text: /No se usa/

    get room_map_room_path(HotelMap.current.blocks.first.code), headers: FRAME
    assert_select "[data-map-detail]", text: /Por confirmar/

    get room_map_room_path("020")
    assert_redirected_to room_map_path(cuarto: "020")
  end

  test "the search finds someone's room and rooms by number" do
    sign_in_as account(@counselor)

    get room_map_search_path(q: "pedró")
    assert_select "[data-map-results] button[data-room='020'][data-persona='#{@boy.id}']", text: /Pedro Prueba/
    assert_select "[data-map-results] button", 1, "sin cuarto (Carla) no sale"

    get room_map_search_path(q: "16")
    assert_select "[data-map-results] button[data-room='164']"
    assert_select "[data-map-results] button[data-room='165']"

    get room_map_search_path(q: "zzz")
    assert_select "[data-map-results-empty]"
  end

  test "the profile's room opens the map with the person marked" do
    sign_in_as account(@counselor)

    get participant_path(@girls.first)
    assert_select "a[href='#{room_map_path(cuarto: "018", persona: @girls.first.id)}']", text: "018"

    get room_path("018")
    assert_select "a[data-room-map-link][href='#{room_map_path(cuarto: "018")}']"
  end

  test "whoever orders the rooms takes one out of use from the map and back; the rest only look" do
    sign_in_as account(@counselor)
    get room_map_room_path("017"), headers: FRAME
    assert_select "[data-map-room-use]", 0
    patch room_map_room_use_path("017")
    assert Room.find_by!(number: "017").purpose_auto?

    sign_in_as account(person("Dora", "director", "M"))
    get room_map_room_path("017"), headers: FRAME
    assert_select "[data-map-room-use=desactivar]"
    assert_difference -> { AuditLog.where(category: "cuartos").count } do
      patch room_map_room_use_path("017")
    end
    assert_redirected_to room_map_path(cuarto: "017")
    assert Room.find_by!(number: "017").purpose_fuera_de_uso?
    get room_map_path
    assert_select "polygon[data-room='017'][data-state=off]"

    patch room_map_room_use_path("017")
    assert Room.find_by!(number: "017").purpose_auto?

    Room.find_by!(number: "019").update!(purpose: :direccion)
    get room_map_room_path("019"), headers: FRAME
    assert_select "[data-map-room-use]", 0
    patch room_map_room_use_path("019")
    assert Room.find_by!(number: "019").purpose_direccion?
  end

  test "from a room's card the director opens its settings and comes back to the map on that room" do
    sign_in_as account(@counselor)
    get room_map_room_path("018"), headers: FRAME
    assert_select "[data-map-room-settings]", 0

    sign_in_as account(person("Dora", "director", "M"))
    get room_map_room_path("018"), headers: FRAME
    back = room_map_path(cuarto: "018")
    assert_select "[data-map-detail='018'] a[href^=?]", room_path("018"), count: 0
    hallway = Hallway.find_by!(name: "A1")
    assert_select "a[data-map-room-settings][href=?]", edit_hallway_path(hallway, volver: back, cuarto: "018", anchor: "cuarto-018")

    get edit_hallway_path(hallway, volver: back, cuarto: "018")
    assert_select "a[href=?]", back, text: /Mapa del hotel/
    assert_select "#cuarto-018[data-room-focused=true]"
    assert_select "input[type=hidden][name=volver][value=?]", back

    room = Room.find_by!(number: "018")
    patch hallway_path(hallway), params: { volver: back, hallway: { name: "A1", rooms_attributes: { "0" => { id: room.id, number: "018", capacity: 3, purpose: "auto" } } } }
    assert_redirected_to back
    assert_equal 3, room.reload.capacity
  end

  test "jovenes don't open the map" do
    sign_in_as account(@girls.first)

    get room_map_path
    assert_redirected_to dashboard_path
    get room_map_search_path(q: "Pedro")
    assert_redirected_to dashboard_path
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
