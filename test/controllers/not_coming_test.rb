require "test_helper"

class NotComingTest < ActionDispatch::IntegrationTest
  setup do
    DashboardFacade.global_cache.clear
    @company = Company.create!(number: 3)
    @hallway = Hallway.create!(name: "A1", position: 1)
    @room = Room.create!(hallway: @hallway, number: "101", capacity: 2, position: 1)
    @juan = participants(:juan)
    @juan.update_columns(company_id: @company.id, room: "101")
    @luis = joven("Luis", company: @company, room: "101")
  end

  def joven(name, **attributes)
    Participant.create!({ first_name: name, last_name: "Mena", age: 15, stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m",
                          gender: "H", rol: :joven }.merge(attributes))
  end

  def answer(value, who = @juan)
    patch participant_event_attendance_path(who), params: { asistencia: value }
    who.reload
  end

  test "marking «No asistirá» frees the place, remembers it and offers the reserve on the ficha" do
    sign_in_as(users(:one))
    answer("no_asistira")

    assert_redirected_to participant_path(@juan, anchor: "no-asistira")
    assert_nil @juan.company_id
    assert_nil @juan.room
    assert_equal "Compañía 3 y cuarto 101", @juan.left_place
    assert_equal({ @company.id => 1 }, Company.jovenes_counts)
    assert_match "(dejó: Compañía 3 y cuarto 101)", AuditLog.order(:created_at).last.summary

    follow_redirect!
    assert_select "[data-not-coming] [data-left-place]", text: "Compañía 3 y cuarto 101"
    assert_select "[data-not-coming] [data-reserve-participant='#{@juan.id}']"
    assert_select "[data-profile-company-suggestions], [data-room-change-open]", 0

    get edit_participant_path(@juan)
    assert_select "select[name='participant[company_id]'][disabled], input[name='participant[room]'][disabled]", 2
  end

  test "changing the answer gives back the company, and the room only while there is a bed" do
    sign_in_as(users(:one))
    answer("no_asistira")
    answer("confirmada")
    assert_equal [ @company, "101", nil, nil ], [ @juan.company, @juan.room, @juan.left_company_id, @juan.left_room ]

    answer("no_asistira")
    joven("Beto", room: "101")
    answer("")
    assert_equal @company, @juan.company
    assert_nil @juan.room
    assert_nil @juan.left_room
    assert_match "ya no hay cama en el cuarto 101", AuditLog.order(:created_at).last.summary
  end

  test "the room isn't given back when it is out of use, of the other gender or empty" do
    { -> { @room.update!(purpose: :fuera_de_uso) } => -> { @room.update!(purpose: :auto) },
      -> { @luis.update_columns(gender: "M") } => -> { @luis.update_columns(gender: "H") },
      -> { @luis.update_columns(room: nil) } => -> { } }.each do |spoil, mend|
      @juan.update_columns(room: "101")
      @juan.answer_event_attendance!("no_asistira", by: "Admin")
      spoil.call
      @juan.answer_event_attendance!("confirmada", by: "Admin")
      assert_nil @juan.reload.room
      assert_equal @company, @juan.company
      mend.call
    end
  end

  test "a renamed room is still the one they left, and a deleted company isn't" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")
    @room.update!(number: "102")
    @company.destroy!
    @juan.reload.answer_event_attendance!("confirmada", by: "Admin")

    assert_equal "102", @juan.reload.room
    assert_nil @juan.company_id
  end

  test "neither the plans nor the pending lists take who isn't coming" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")

    assert_not_includes RoomPlanner.people, @juan
    assert_not_includes CompanyPlanner.jovenes, @juan
    %w[sin_compania sin_cuarto sin_asistencia].each { |key| assert_not_includes Participant.jovenes.by_pending(key), @juan, key }
    assert_equal [ @juan ], Participant.jovenes.by_pending("no_asistira").to_a

    sign_in_as(users(:one))
    get rooms_path
    assert_no_match @juan.full_name, css_select("main").to_s
    get room_change_path(@juan), headers: { "Turbo-Frame" => "room_change" }
    assert_response :not_found
    assert_equal :stale, RoomChange.apply(person: @juan, number: "101", from: nil).status
  end

  test "a company given meanwhile is kept for later, not occupied" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")
    other = Company.create!(number: 4)
    @juan.reload.update!(company: other)
    assert_nil @juan.reload.company_id

    @juan.answer_event_attendance!("confirmada", by: "Admin")
    assert_equal other, @juan.reload.company
  end

  test "rebuilding every company forgets the one they left" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")
    CompanyPlanner.new(mode: "pendientes").call.apply!
    assert_equal @company, @juan.reload.left_company
    CompanyPlanner.new(mode: "todos", seed: 1).call.apply!
    assert_nil @juan.reload.left_company_id
  end

  test "the event's preparation suggests the reserve" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")
    sign_in_as(users(:one))

    get event_readiness_path
    assert_select "[data-readiness-row='no_asistira'][data-readiness-count='1'] a[data-readiness-list][href=?]", participants_path(pendiente: "no_asistira")
    get participants_path(pendiente: "no_asistira")
    assert_includes response.body, @juan.full_name
    assert_not_includes response.body, @luis.full_name

    post reserves_path, params: { participant_id: @juan.id }
    get event_readiness_path
    assert_select "[data-readiness-row='no_asistira'][data-readiness-count='0']"
  end

  test "back from the reserve a joven recovers the place, unless still not coming" do
    sign_in_as(users(:one))
    post reserves_path, params: { participant_id: @juan.id }
    get reserves_path
    assert_select "form[data-turbo-confirm-detail*='Compañía 3 y cuarto 101']"
    patch restore_reserve_path(@juan)
    assert_match "con su compañía y su cuarto", flash[:notice]
    assert_equal [ @company, "101" ], [ @juan.reload.company, @juan.room ]

    answer("no_asistira")
    post reserves_path, params: { participant_id: @juan.id }
    patch restore_reserve_path(@juan)
    assert_match "no asistirá", flash[:notice]
    assert_nil @juan.reload.company_id
    answer("confirmada")
    assert_equal [ @company, "101" ], [ @juan.company, @juan.room ]
  end

  test "who arrives anyway is confirmed and recovers the place, and can't be marked as not coming" do
    @juan.answer_event_attendance!("no_asistira", by: "Admin")
    ScanWindow.activate!(ScanWindow.arrival)
    sign_in_as(users(:one))
    get checkins_path
    assert_select "[data-checkin-scanner-total-value='1']"

    post checkins_path, params: { checkins: [ { participant_id: @juan.id, client_token: "a" } ] }, as: :json
    body = response.parsed_body
    assert_equal "Compañía 3", body["results"].first["participant"]["company"]
    assert_equal [ 1, 2 ], body.values_at("arrived", "total")
    assert @juan.reload.event_attendance_confirmada?
    assert_equal "101", @juan.room

    answer("no_asistira")
    assert_match "ya registró su llegada", flash[:alert]
    assert @juan.event_attendance_confirmada?

    link = BishopLink.create!(ward: "la_rotonda", expires_on: 1.week.from_now, created_by_name: "Admin")
    patch bishop_form_attendance_path(link.token), params: { joven: @juan.id, asistencia: "no_asistira" }
    assert_response :conflict
  end

  test "the bishop's answer frees the place without offering the reserve nor naming it" do
    link = BishopLink.create!(ward: "la_rotonda", expires_on: 1.week.from_now, created_by_name: "Admin")
    patch bishop_form_attendance_path(link.token), params: { joven: @juan.id, asistencia: "no_asistira" }
    assert_response :success
    assert_nil @juan.reload.company_id
    assert_no_match(/reserva|Compañía 3/, response.body)

    patch bishop_form_attendance_path(link.token), params: { joven: @juan.id, asistencia: "confirmada" }
    assert_equal [ @company, "101" ], [ @juan.reload.company, @juan.room ]
  end

  test "registro marks it but leaves the reserve to coordination" do
    area = LogisticsArea.create!(name: "Registro", checkin: true)
    rosa = Participant.create!(first_name: "Rosa", last_name: "Paz", age: 30, stake: "las_americas", shirt_number: "m", gender: "M",
                               rol: :logistica, logistics_area: area)
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Registro123!", participant: rosa))
    answer("no_asistira")
    follow_redirect!
    assert_select "[data-not-coming]", text: /Coordinación decide/
    assert_select "[data-reserve-participant]", 0
  end
end
