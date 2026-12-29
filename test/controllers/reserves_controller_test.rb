require "test_helper"

class ReservesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 1)
    @counselor = participants(:maria)
    @counselor.update!(company: @company, room: "101")
  end

  test "full access moves a counselor to the reserve: it leaves its company and every list" do
    sign_in_as(users(:one))
    get edit_participant_path(@counselor)
    assert_select "form[data-turbo-confirm-button='Sí, archivar'] [data-reserve-participant='#{@counselor.id}']"

    assert_difference -> { AuditLog.where(category: :participantes, action: "reserved").count }, 1 do
      post reserves_path, params: { participant_id: @counselor.id }
    end
    assert_redirected_to reserves_path

    reserved = Participant.in_reserve.find(@counselor.id)
    assert_nil reserved.company_id
    assert_nil reserved.room
    assert_empty Membership.where(participant_id: @counselor.id)
    assert_nil Participant.find_by(id: @counselor.id)
    assert_not_includes Participant.staff, reserved
    assert_equal 0, Participant.where(rol: :consejero).count

    get reserves_path
    assert_select "[data-reserve-row='#{@counselor.id}']", text: /María García/
    assert_select "form[data-turbo-confirm-button='Sí, devolver'] [data-reserve-restore='#{@counselor.id}']"
    assert_select "form[data-turbo-confirm-button='Sí, borrar'] [data-reserve-destroy='#{@counselor.id}']"

    get staff_participants_path
    assert_response :success
    assert_no_match "María García", response.body

    get participant_path(@counselor)
    assert_response :not_found
  end

  def person(rol, first_name, **attributes)
    Participant.create!(first_name: first_name, last_name: "Reserva", age: rol == :joven ? 15 : 30, gender: "H", rol: rol,
                        stake: "bello_horizonte", ward: "la_rotonda", shirt_number: :m, **attributes)
  end

  test "every role goes to the reserve and leaves the lists" do
    sign_in_as(users(:one))
    Participant.rols.each_key do |rol|
      one = Participant.where(rol: rol).first || person(rol, rol.humanize)
      get edit_participant_path(one)
      assert_select "[data-reserve-participant='#{one.id}']", 1, rol
      post reserves_path, params: { participant_id: one.id }
      assert_redirected_to reserves_path
      assert Participant.in_reserve.exists?(one.id), rol
      assert_not Participant.exists?(one.id), rol
    end
  end

  test "the reserve filters like the jóvenes and staff lists, by role too" do
    joven = person(:joven, "Beto").tap(&:reserve!)
    logistica = person(:logistica, "Carlos", stake: "las_americas", ward: "las_mercedes").tap(&:reserve!)
    sign_in_as(users(:one))
    shown = ->(params) { get(reserves_path(params)) && css_select("[data-reserve-row]").map { |row| row["data-reserve-row"] } }

    assert_equal [ joven.id, logistica.id ].sort, shown.({}).sort
    assert_select "select[name=rol] option[value=joven]"
    assert_select "input[name=company], select[name=pendiente]", false
    assert_equal [ joven.id ], shown.({ rol: "joven" })
    assert_select "[data-active-filter=rol]", text: "Joven"
    assert_equal [ logistica.id ], shown.({ stake: "las_americas" })
    assert_equal [ logistica.id ], shown.({ query: "cárlos" })
    assert_empty shown.({ gender: "M" })
    assert_select "a[href='#{reserves_path}']", text: "Limpiar filtros"

    get reserves_path, headers: { "Sec-CH-UA-Mobile" => "?1" }
    assert_select "[data-reserve-card]", 2
    assert_select "[data-reserve-row]", false
  end

  test "nobody sends their own ficha nor the superadmin's to the reserve" do
    director = person(:director, "Diego")
    sign_in_as(User.create!(email_address: "diego@fsy.com", password: "Director1!", participant: director))
    post reserves_path, params: { participant_id: director.id }
    assert_nil director.reload.reserved_at

    admin = person(:logistica, "Ana")
    User.create!(email_address: "ana@fsy.com", password: "Admin1234!", participant: admin, superadmin: true)
    post reserves_path, params: { participant_id: admin.id }
    assert_nil admin.reload.reserved_at
  end

  test "a leader in the reserve frees the place, and can't come back while it's taken" do
    first = person(:director, "Diego").tap(&:reserve!)
    second = person(:director, "Esteban")
    sign_in_as(users(:one))

    patch restore_reserve_path(first)
    assert_redirected_to reserves_path
    assert_match "Esteban", flash[:alert]
    assert Participant.in_reserve.exists?(first.id)

    second.reserve!
    patch restore_reserve_path(first)
    assert Participant.exists?(first.id)
  end

  test "a joven with an open infirmary visit stays until it ends" do
    joven = participants(:juan)
    visit = InfirmaryVisit.admit_directly(joven, by: nil, reason: "fiebre")
    visit.save!
    sign_in_as(users(:one))
    post reserves_path, params: { participant_id: joven.id }
    assert_nil joven.reload.reserved_at

    visit.update!(status: :alta, disposition: :regreso, discharged_at: Time.current)
    post reserves_path, params: { participant_id: joven.id }
    assert Participant.in_reserve.exists?(joven.id)

    get infirmary_visits_path(periodo: "todas")
    assert_response :success
    assert_no_match joven.full_name, css_select("main").to_s
    get dashboard_path
    assert_response :success
  end

  test "tonight's Conteo goes on without a joven sent to the reserve, and their mark comes back with them" do
    joven = person(:joven, "Beto", company: @company)
    other = person(:joven, "Carlos", company: @company)
    attendance = NightAttendance.new(company: @company, gender: "H", night_on: NightAttendance.current_night)
    entries = { joven.id => { status: "ausente", absence_reason: "enfermeria" }, other.id => { status: "presente" } }
    assert attendance.record(entries, taken_by: nil)

    joven.reserve!
    attendance = NightAttendance.includes(marks: :participant).find(attendance.id)
    assert_equal "1 presente y 0 ausentes", attendance.tally
    assert attendance.record({ other.id => { status: "ausente", absence_reason: "enfermeria" } }, taken_by: nil), attendance.errors.full_messages.to_sentence
    sign_in_as(users(:one))
    get night_attendances_path
    assert_response :success
    get company_night_attendance_path(@company, genero: "H")
    assert_response :success

    joven.restore_from_reserve!
    assert_equal 2, NightAttendance.find(attendance.id).marks.size
  end

  test "whoever followed a stake stops following it" do
    auxiliar = person(:auxiliar, "Luis")
    StakeFollower.create!(participant: auxiliar, stake: "bello_horizonte")
    auxiliar.reserve!
    sign_in_as(users(:one))

    assert_empty StakeFollower.all
    get document_trackings_path
    assert_response :success
  end

  test "what a bishop sent for a joven in the reserve waits out of sight" do
    joven = participants(:juan)
    link = BishopLink.create!(ward: "la_rotonda", expires_on: 1.week.from_now, created_by_name: "Admin")
    DocumentSubmission.new(bishop_link: link, participant: joven, status: :pending).save!(validate: false)
    joven.reserve!
    sign_in_as(users(:one))

    get document_submissions_path
    assert_response :success
    assert_equal 0, DocumentSubmission.outside_reserve.count
    joven.restore_from_reserve!
    assert_equal 1, DocumentSubmission.outside_reserve.count
  end

  test "a special room rule with someone in the reserve doesn't break its page" do
    raul = person(:joven, "Raúl")
    RoomRule.create!(participant: participants(:juan), other: raul, kind: :separados)
    raul.reserve!
    sign_in_as(users(:one))
    get room_rules_path
    assert_response :success
  end

  test "uploading someone who is in the reserve doesn't create a second ficha" do
    joven = person(:joven, "Beto", identity_document: "0011201100001A")
    values = { first_name: "Beto", last_name: "Reserva", identity_document: "0011201100001A", rol: "joven", stake: "Bello Horizonte",
               ward: "La Rotonda", gender: "H", age: 15, shirt_number: "M" }
    joven.reserve!

    evaluation = ImportRowEvaluator.new(values).evaluate
    assert evaluation.blocking?
    assert_includes evaluation.issues.map { |issue| issue["text"] }, ImportRowEvaluator::IN_RESERVE
  end

  test "a counselor back from the reserve returns without company" do
    @counselor.reserve!
    sign_in_as(users(:one))

    patch restore_reserve_path(@counselor)
    assert_redirected_to participant_path(@counselor)
    assert_nil @counselor.reload.reserved_at
    assert_includes Participant.counselors, @counselor
    assert_nil @counselor.company_id
  end

  test "from the reserve a counselor is deleted for good, with its account" do
    user = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: @counselor)
    @counselor.reserve!
    sign_in_as(users(:one))

    assert_difference -> { Participant.unscoped.count } => -1, -> { User.count } => -1 do
      delete reserve_path(@counselor)
    end
    assert_redirected_to reserves_path
    assert_not User.exists?(user.id)
  end

  test "a participant outside the reserve can't be deleted from it" do
    sign_in_as(users(:one))
    delete reserve_path(@counselor)

    assert_response :not_found
    assert Participant.exists?(@counselor.id)
  end

  test "a counselor in the reserve can't sign in and its open sessions end" do
    user = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: @counselor)
    sign_in_as(user)
    get dashboard_path
    assert_response :success

    @counselor.reserve!
    get dashboard_path
    assert_redirected_to new_session_path

    assert_empty user.sessions.reload
    assert_no_difference -> { Session.count } do
      post session_path, params: { email_address: "maria@fsy.com", password: "Consejera1!" }
    end
    assert_redirected_to new_session_path
  end

  test "without full access there is no reserve" do
    coordinator = participants(:juan).dup
    coordinator.update!(rol: :auxiliar, first_name: "Luis")
    sign_in_as(User.create!(email_address: "luis@fsy.com", password: "Auxiliar1!", participant: coordinator))

    get reserves_path
    assert_redirected_to dashboard_path
    post reserves_path, params: { participant_id: @counselor.id }
    assert_nil @counselor.reload.reserved_at

    get dashboard_path
    assert_select "a[href='#{reserves_path}']", false
  end

  test "full access finds Reserva in the menu" do
    sign_in_as(users(:one))
    get dashboard_path

    assert_select "a[href='#{reserves_path}']"
  end
end
