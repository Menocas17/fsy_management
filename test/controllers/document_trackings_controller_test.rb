require "test_helper"

class DocumentTrackingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @juan = participants(:juan)
    @auxiliar = person("Rosa", "auxiliar", "M")
    @registro = person("Leo", "logistica", "H", logistics_area: LogisticsArea.create!(name: "Registro", checkin: true))
  end

  test "full access sees every stake and each ward's figures with who misses what" do
    sign_in_as(users(:one))
    complete = person("Ana", "joven", "M", identity_document: "C123456", event_attendance: :confirmada)
    complete.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
    complete.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")

    half = person("Eva", "joven", "M", identity_document: "C654321")
    half.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")

    get document_trackings_path
    assert_response :success
    assert_select "[data-stake-summary='bello_horizonte'] [data-figure='pending']", text: "2"
    assert_select "[data-stake-summary]", Participant.stakes.size
    assert_select "[data-stake-summary='bello_horizonte'] [data-figure='total']", text: "3"

    get document_tracking_path("bello_horizonte")
    assert_response :success
    assert_select "[data-ward-row='la_rotonda'] [data-figure='total']", text: "3"
    assert_select "[data-ward-row='la_rotonda'] [data-figure='identity']", text: "2"
    assert_select "[data-ward-row='la_rotonda'] [data-figure='pending']", text: "2"
    assert_select "[data-pending-joven='#{@juan.id}'] [data-missing-part]", 4
    assert_select "[data-pending-joven='#{complete.id}']", 0
    assert_select "[data-ward-row='ducuali']", text: /Todavía no hay jóvenes/
  end

  test "what is uploaded straight to a joven's ficha counts, without the document's number" do
    sign_in_as(users(:one))
    @juan.update_columns(identity_document: nil)
    patch participant_document_photo_path(@juan), params: { identity_document_photo: fixture_file_upload("tiny.png", "image/png") }
    patch participant_permit_path(@juan, kind: SignedPermits::KINDS["registration_form"][:slug]), params: { file: fixture_file_upload("manual.pdf", "application/pdf") }
    patch participant_permit_path(@juan, kind: SignedPermits::KINDS["authorization"][:slug]), params: { file: fixture_file_upload("tiny.png", "image/png") }

    get document_trackings_path
    %w[identity registration_form authorization pending].each do |figure|
      assert_select "[data-stake-summary='bello_horizonte'] [data-figure='#{figure}']", text: "1"
    end
    get document_tracking_path("bello_horizonte")
    assert_select "[data-pending-joven='#{@juan.id}'] [data-missing-part]", 1
    assert_select "[data-pending-joven='#{@juan.id}'] [data-missing-part='attendance']"
    assert_not_includes Participant.by_pending("sin_documentos"), @juan

    @juan.update_columns(event_attendance: Participant.event_attendances[:confirmada])
    get document_tracking_path("bello_horizonte")
    assert_select "[data-ward-row='la_rotonda'] [data-ward-complete]"
    assert_equal [ 1, 1 ], DocumentTracking.ward_counts[%w[bello_horizonte la_rotonda]]
  end

  test "the bar counts every part already in, while pending still counts jóvenes missing any" do
    sign_in_as(users(:one))
    person("Ana", "joven", "M", identity_document: "C123456", event_attendance: :confirmada)
    person("Eva", "joven", "M", identity_document: "C654321")
    @juan.update_columns(identity_document: nil, event_attendance: nil)

    get document_trackings_path
    assert_select "[data-stake-summary='bello_horizonte'] [data-percent]", text: "25 %"
    assert_select "[data-stake-summary='bello_horizonte'] [role=progressbar][aria-valuenow='3'][aria-valuemax='12']"
    assert_select "[data-stake-summary='bello_horizonte'] [data-figure='pending']", text: "3"
    assert_select "[data-stake-summary='villa_flor'] [data-percent]", text: "0 %"
    get document_tracking_path("bello_horizonte")
    assert_select "[data-ward-row='la_rotonda'] [data-percent]", text: "25 %"
    assert_select "[data-ward-row='la_rotonda'] [data-figure='pending']", text: "3"
  end

  test "the bar never says 100 % while someone is pending" do
    summary = DocumentTracking::Summary.new(stake: "bello_horizonte", total: 100, identity: 100, registration_form: 100, authorization: 100, attendance: 99, complete: 99)
    assert_equal [ 99, 1 ], [ summary.percent, summary.pending ]
  end

  test "what a bishop sent and waits for review shows as in review" do
    sign_in_as(users(:one))
    link = BishopLink.create!(ward: "la_rotonda", bishop_name: "Hno. Ruiz", expires_on: Date.current + 10, created_by_name: "Admin", asks_permits: true)
    submission = link.submissions.new(participant: @juan, includes_document: false)
    submission.authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    submission.save!

    get document_tracking_path("bello_horizonte")
    assert_select "[data-ward-row='la_rotonda'] [data-ward-leader]", text: "Hno. Ruiz"
    assert_select "[data-pending-joven='#{@juan.id}'] [data-in-review='authorization']"
    assert_select "[data-pending-joven='#{@juan.id}'] [data-missing-part]", 3
  end

  test "full access assigns coordinadores auxiliares and registro to a stake, and they see only theirs" do
    sign_in_as(users(:one))
    get document_tracking_path("bello_horizonte")
    assert_select "select[name=participant_id] option[value='#{@auxiliar.id}']"
    assert_select "select[name=participant_id] option[value='#{participants(:maria).id}']", 0

    assert_difference -> { AuditLog.where(category: :participantes, action: "assigned_staff").count }, 1 do
      post stake_followers_path, params: { stake: "bello_horizonte", participant_id: @auxiliar.id }
    end
    assert_redirected_to document_tracking_path("bello_horizonte", anchor: "seguimiento")
    post stake_followers_path, params: { stake: "las_americas", participant_id: participants(:maria).id }
    assert_equal [ "bello_horizonte" ], StakeFollower.pluck(:stake)

    sign_in_as(account(@auxiliar))
    get document_trackings_path
    assert_select "[data-stake-summary]", 1
    assert_select "[data-stake-summary='bello_horizonte']"
    get document_tracking_path("las_americas")
    assert_redirected_to document_trackings_path
    get document_tracking_path("bello_horizonte")
    assert_response :success
    assert_select "[data-remove-follower]", 0
    post stake_followers_path, params: { stake: "villa_flor", participant_id: @auxiliar.id }
    assert_redirected_to document_trackings_path
    assert_equal 1, StakeFollower.count
  end

  test "registro sees every stake and can switch to its own; others without a stake don't get in" do
    StakeFollower.create!(participant: @registro, stake: "villa_flor")
    sign_in_as(account(@registro))
    get document_trackings_path
    assert_select "[data-stake-summary]", Participant.stakes.size
    get document_trackings_path(vista: "mias")
    assert_select "[data-stake-summary]", 1

    sign_in_as(account(person("Teo", "auxiliar", "H")))
    get document_trackings_path
    assert_redirected_to dashboard_path
  end

  test "removing someone from a stake is logged" do
    follower = StakeFollower.create!(participant: @auxiliar, stake: "bello_horizonte")
    sign_in_as(users(:one))

    assert_difference -> { StakeFollower.count }, -1 do
      delete stake_follower_path(follower)
    end
    assert_equal "removed_staff", AuditLog.last.action
  end

  test "a joven's ficha says in green or red how their documents and permits stand" do
    sign_in_as(users(:one))
    get participant_path(@juan)
    assert_select "a[href='#permisos'] [data-document-status=pendiente]", text: /Faltan identificación, formulario, autorización y asistencia/
    assert_select "[data-document-part=identity][data-state=missing]"

    link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin", asks_permits: true)
    submission = link.submissions.new(participant: @juan, includes_document: false)
    submission.authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    submission.save!
    @juan.update_columns(identity_document: "C123456")
    @juan.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
    get participant_path(@juan)
    assert_select "[data-document-status=pendiente]", text: "Faltan autorización y asistencia"
    assert_select "[data-document-part=authorization][data-state=review]", text: /en revisión/

    @juan.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    get participant_path(@juan)
    assert_select "[data-document-status=pendiente]", text: "Falta asistencia"
    patch participant_event_attendance_path(@juan), params: { asistencia: "confirmada" }
    assert_equal "Confirmó que Juan Pérez asistirá al FSY", AuditLog.last.summary

    sign_in_as(account(@auxiliar))
    get participant_path(@juan)
    assert_select "[data-document-status=completo]", text: "Documentos, permisos y asistencia completos"
    assert_select "a[href='#permisos'] [data-document-status]", 0
    assert_select "[data-document-parts]", 0

    get participant_path(@auxiliar)
    assert_select "[data-document-status]", 0
  end

  test "a joven who isn't coming shows as such, and only full access or registro change it on the ficha" do
    sign_in_as(users(:one))
    patch participant_event_attendance_path(@juan), params: { asistencia: "no_asistira" }
    get participant_path(@juan)
    assert_select "[data-document-status=pendiente]", text: "No asistirá al FSY"
    get document_tracking_path("bello_horizonte")
    assert_select "[data-pending-joven='#{@juan.id}'] [data-not-coming]", 1
    assert_select "[data-pending-joven='#{@juan.id}'] [data-missing-part]", 0

    sign_in_as(account(@auxiliar))
    patch participant_event_attendance_path(@juan), params: { asistencia: "confirmada" }
    assert @juan.reload.event_attendance_no_asistira?

    sign_in_as(account(@registro))
    patch participant_event_attendance_path(@juan), params: { asistencia: "" }
    assert_nil @juan.reload.event_attendance
  end

  test "whoever follows a stake sees how it goes on their home page" do
    StakeFollower.create!(participant: @auxiliar, stake: "bello_horizonte")
    sign_in_as(account(@auxiliar))
    get dashboard_path
    assert_select "[data-my-stakes] a[data-my-stake='bello_horizonte'][href=?]", document_tracking_path("bello_horizonte")
    assert_select "[data-my-stake-pending='1']"

    sign_in_as(account(person("Teo", "auxiliar", "H")))
    get dashboard_path
    assert_select "[data-my-stakes]", 0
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
