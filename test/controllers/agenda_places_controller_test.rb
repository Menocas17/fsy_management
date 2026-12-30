require "test_helper"

class AgendaPlacesControllerTest < ActionDispatch::IntegrationTest
  setup do
    day = Rails.configuration.x.event_start_on.to_s
    @lunch, @dinner = [ [ "Almuerzo", "12:00", "13:00", "Comedor" ], [ "Cena", "18:00", "19:00", "comedor " ] ].map do |title, from, to, place|
      Activity.create!(title: title, category: :comida, date: day, start_time: from, end_time: to, location: place)
    end
    sign_in_as(users(:one))
  end

  test "a pin is put anywhere once and serves every activity there" do
    get agenda_activity_path(@lunch)
    assert_select "a[href^=?]", agenda_place_path("comedor"), text: "Ubicar en el mapa"

    assert_no_difference -> { Alert.count } do
      patch agenda_place_path("comedor"), params: { x: "420.5", y: "700.25" }
    end
    assert_redirected_to agenda_places_path
    assert_equal [ "Comedor", 420.5, 700.3, nil ], AgendaPlaces.for("Comedor").to_h.values
    assert_match "Ubicó «Comedor» en el mapa del hotel", AuditLog.agenda.recent.first.summary

    [ @lunch, @dinner ].each do |activity|
      get agenda_activity_path(activity)
      assert_select "a[data-activity-map][href=?]", agenda_activity_map_path(activity)
    end
    get agenda_places_path
    assert_select "[data-agenda-location=comedor]", text: /En el mapa/
  end

  test "on a reference of the plan it takes its name and exact point" do
    reference = HotelMap.current.place("02")
    patch agenda_place_path("comedor"), params: { x: "1", y: "1", referencia: "02" }
    assert_equal [ reference.name, reference.x, reference.y, "02" ], AgendaPlaces.for("Comedor").to_h.values
  end

  test "a point outside the plan or without pin saves nothing, and the pin can be removed" do
    [ { x: "99999", y: "10" }, { x: "", y: "" }, { x: "NaN", y: "5" } ].each do |point|
      patch agenda_place_path("comedor"), params: point
      assert_nil AgendaPlaces.for("Comedor")
    end
    patch agenda_place_path("comedor"), params: { x: "400", y: "400" }
    delete agenda_place_path("comedor")
    assert_nil AgendaPlaces.for("Comedor")
    patch agenda_place_path("otro"), params: { x: "400", y: "400" }
    assert_nil AgendaPlaces.for("Otro")
  end

  test "a joven sees the place but never who sleeps where, and can't change it" do
    AgendaPlaces.locate("comedor", x: 420, y: 700)
    participants(:juan).update_columns(room: HotelMap.current.rooms.first.number)
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))
    get agenda_activity_map_path(@lunch)
    assert_response :success
    assert_select "[data-hotel-map-target=pin][data-x='420.0']"
    assert_select ".hotel-map-room[data-state]:not([data-state=empty])", 0
    assert_select "[data-hotel-map-target=search], turbo-frame#room_map_detail, [data-hotel-map-target=spotSave]", 0

    get agenda_places_path
    assert_redirected_to dashboard_path
    patch agenda_place_path("comedor"), params: { x: "500", y: "500" }
    assert_equal 420.0, AgendaPlaces.for("Comedor").x
  end

  test "an activity whose place isn't on the map goes back to the agenda" do
    get agenda_activity_map_path(@lunch)
    assert_redirected_to agenda_path(date: @lunch.day, activity_id: @lunch.id)
  end
end
