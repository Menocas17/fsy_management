require "test_helper"

class StaffArrivalTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:one))
    @joven = participants(:juan)
    @counselor = participants(:maria)
    @logistics = Participant.create!(first_name: "Luis", last_name: "Mena", age: 40, stake: "las_americas", shirt_number: "m", gender: "H", rol: :logistica)
  end

  test "direction opens the staff arrival from the opening plan, and it stays in Historial" do
    assert_difference -> { AuditLog.where(action: "staff_arrival_scan_opened").count } do
      patch scan_windows_settings_path, params: { scan: "staff_arrival", volver: settings_path(anchor: "settings-opening") }
    end
    assert ScanWindow.staff_arrival.active?

    get settings_path
    assert_select "[data-opening-step=staff_arrival][data-opening-state=hecho]", text: /Abierto ahora/

    patch scan_windows_settings_path, params: { scan: "arrival" }
    assert ScanWindow.arrival.active?
    assert_equal 1, AuditLog.where(action: "staff_arrival_scan_closed").count
    assert_equal 1, AuditLog.where(action: "arrival_scan_opened").count
  end

  test "the scanner opens the staff arrival, which takes staff and turns jóvenes away" do
    ScanWindow.activate!(ScanWindow.staff_arrival)

    get checkins_path
    assert_redirected_to checkins_path(registro: "staff")
    follow_redirect!
    assert_select "h1", "Llegada del staff"
    assert_includes response.body, "de 2 del staff registrados"
    assert_select "[data-staff-progress]", text: /Avance de la llegada del staff/

    get checkins_roster_path(registro: "staff"), headers: { "Accept" => "application/json" }
    assert_equal [ @logistics.id, @counselor.id ].sort, response.parsed_body["people"].map { _1["id"] }.sort

    post register_checkins_path(registro: "staff"), params: { checkins: [ { participant_id: @counselor.id, client_token: "s1" },
                                                                          { participant_id: @joven.id, client_token: "s2" } ] }, as: :json
    assert_equal %w[registered unknown], response.parsed_body["results"].map { _1["status"] }
    assert_equal 1, response.parsed_body["arrived"]
    assert Checkin.exists?(participant: @counselor)
    assert_equal 0, TrainingAttendance.count, "no cuenta como capacitación"
  end

  test "the jóvenes' arrival keeps counting only jóvenes" do
    Checkin.register(participant: @counselor, recorded_by: nil)
    ScanWindow.activate!(ScanWindow.arrival)

    get checkins_path
    assert_includes response.body, "de 1 jóvenes registrados"
    assert_select "[data-arrived]", text: "0"
    assert_select "[data-recent-checkins] li", 0
  end

  test "voiding a staff arrival only touches the staff list" do
    ScanWindow.activate!(ScanWindow.staff_arrival)
    joven_checkin, = Checkin.register(participant: @joven, recorded_by: nil)

    post register_checkins_path(registro: "staff"), params: { checkins: [ { kind: "void", client_token: "v", record_id: joven_checkin.id, reason: "otro" } ] }, as: :json
    assert_equal "void_missing", response.parsed_body["results"].first["status"]
    assert Checkin.exists?(joven_checkin.id)
  end

  test "the TV screen shows the staff arrival by group, without names" do
    ScanWindow.activate!(ScanWindow.staff_arrival)
    Checkin.register(participant: @counselor, recorded_by: nil)

    get tv_screen_path(TvScreen.regenerate!)
    assert_select "[data-tv-registro]", text: /Llegada del staff/
    assert_select ".tv-donut-center", text: /50%\s*del staff/
    assert_select ".tv-stake", text: %r{Consejeros\s*1 / 1}
    assert_select ".tv-stake", text: %r{Logística\s*0 / 1}
    assert_not_includes response.body, "María"
    assert_not_includes response.body, "Mena"
  end
end
