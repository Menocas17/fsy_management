require "test_helper"

class AgendaPlacesControllerTest < ActionDispatch::IntegrationTest
  setup do
    day = Rails.configuration.x.event_start_on.to_s
    @lunch, @dinner = [ [ "Almuerzo", "12:00", "13:00", "Comedor" ], [ "Cena", "18:00", "19:00", "comedor " ] ].map do |title, from, to, place|
      Activity.create!(title: title, category: :comida, date: day, start_time: from, end_time: to, location: place)
    end
    sign_in_as(users(:one))
  end

  test "a place is located once and serves every activity there" do
    get agenda_activity_path(@lunch)
    assert_select "a", text: "Ubicar en el mapa"

    get agenda_places_path
    assert_select "select[name='lugares[comedor]']", 1
    assert_no_difference -> { Alert.count } do
      patch agenda_places_path, params: { lugares: { comedor: "02", otro: "03" } }
    end
    assert_equal({ "comedor" => "02" }, AgendaPlaces.codes)
    assert_match "Ubicó en el mapa del hotel: Comedor", AuditLog.agenda.recent.first.summary

    [ @lunch, @dinner ].each do |activity|
      get agenda_activity_path(activity)
      assert_select "a[data-activity-map][href=?]", agenda_activity_map_path(activity)
    end
  end

  test "saving without changes notes nothing, and an unknown place leaves it unlocated" do
    AgendaPlaces.update("comedor" => "02")
    assert_no_difference(-> { AuditLog.count }) { patch agenda_places_path, params: { lugares: { comedor: "02" } } }
    patch agenda_places_path, params: { lugares: { comedor: "zz" } }
    assert_empty AgendaPlaces.codes
  end

  test "a joven sees the place but never who sleeps where, and can't change it" do
    AgendaPlaces.update("comedor" => "02")
    participants(:juan).update_columns(room: HotelMap.current.rooms.first.number)
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))
    get agenda_activity_map_path(@lunch)
    assert_response :success
    assert_select "[data-agenda-place='02'] [data-hotel-map-target=pin]"
    assert_select ".hotel-map-room[data-state]:not([data-state=empty])", 0
    assert_select "[data-hotel-map-target=search], turbo-frame#room_map_detail", 0

    get agenda_places_path
    assert_redirected_to dashboard_path
    patch agenda_places_path, params: { lugares: { comedor: "03" } }
    assert_equal "02", AgendaPlaces.codes["comedor"]
  end

  test "an activity whose place isn't on the map goes back to the agenda" do
    get agenda_activity_map_path(@lunch)
    assert_redirected_to agenda_path(date: @lunch.day, activity_id: @lunch.id)
  end
end
