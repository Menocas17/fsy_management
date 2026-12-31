require "test_helper"

class EventReadinessTest < ActionDispatch::IntegrationTest
  BEFORE_EVENT = Time.zone.local(2026, 12, 20, 10)

  setup do
    DashboardFacade.global_cache.clear
    @juan = participants(:juan)
    @maria = participants(:maria)
  end

  def sign_in_with_role(rol, email)
    person = Participant.create!(first_name: "Ana", last_name: rol.to_s.humanize, age: 40, stake: "las_americas",
                                 shirt_number: "m", gender: "M", rol: rol)
    sign_in_as(User.create!(email_address: email, password: "Preparar1!", participant: person))
    person
  end

  test "the home shows only the summary, each group opening its part of the detail" do
    @juan.update_columns(room: nil, contact_info: {})
    sign_in_as(users(:one))

    travel_to(BEFORE_EVENT) { get dashboard_path }

    assert_select "[data-event-readiness]" do
      assert_select "a[data-readiness-detail][href=?]", event_readiness_path, text: /por resolver/
      assert_select "a[data-readiness-group='jovenes'][href=?]", event_readiness_path(anchor: "preparacion-jovenes"), text: /1 sin compañía/
      assert_select "a[data-readiness-group='fichas']", text: /1 sin contacto de emergencia/
      assert_select "[data-readiness-row]", 0
    end
  end

  test "the detail page lists what's missing, each row opening the filtered list" do
    @juan.update_columns(room: nil, birth_date: nil, contact_info: {})
    company = Company.create!(number: 4)
    Membership.create!(associable: company, participant: @maria, role: :consejero)
    sign_in_as(users(:one))

    get event_readiness_path

    assert_response :success
    assert_select "[data-event-readiness]" do
      assert_select "[data-readiness-row='sin_compania'][data-readiness-count='1'] a[href=?]", participants_path(pendiente: "sin_compania")
      assert_select "[data-readiness-row='sin_cuarto'][data-readiness-count='1']"
      assert_select "[data-readiness-row='sin_emergencia'][data-readiness-count='1']"
      assert_select "[data-readiness-row='sin_nacimiento'][data-readiness-count='1']"
      assert_select "[data-readiness-row='sin_talla'][data-readiness-count='0']", text: /Todas las fichas tienen talla de camisa/
      assert_select "[data-readiness-row='sin_talla'] a", 0
      assert_select "[data-readiness-row='sin_cuenta'][data-readiness-count='1'] a[href=?]", staff_participants_path(pendiente: "sin_cuenta")
      assert_select "[data-readiness-row='consejero_H'][data-readiness-count='1']"
      assert_select "[data-readiness-companies='consejero_H'] a", text: "Compañía 4"
      assert_select "[data-readiness-row='consejero_M'][data-readiness-count='0']"
      assert_select "[data-readiness-row='sin_compania'] a[data-readiness-list][href=?]", participants_path(pendiente: "sin_compania"), text: /Ver quiénes/
      assert_select "[data-readiness-row='sin_compania'] a[data-readiness-action][href=?]", company_plan_path(modo: "pendientes"), text: /Repartir jóvenes/
      assert_select "[data-readiness-row='sin_cuarto'] a[data-readiness-action][href=?]", room_plan_path, text: /Ordenar cuartos/
      assert_select "[data-readiness-row='sin_documentos'][data-readiness-count='1'] a[data-readiness-list][href=?]", participants_path(pendiente: "sin_documentos")
      assert_select "[data-readiness-row='sin_documentos'] a[data-readiness-action][href=?]", document_trackings_path, text: /Avance por estaca/
      assert_select "[data-readiness-row='sin_asistencia'][data-readiness-count='1'] a[data-readiness-list][href=?]", participants_path(pendiente: "sin_asistencia")
    end
    assert_select "[data-readiness-summary][data-readiness-total='8']", text: /8 revisiones pendientes/
  end

  test "with nothing left the detail says everything is ready, and the home keeps one line" do
    company = Company.create!(number: 4)
    @juan.update_columns(company_id: company.id, room: "101", birth_date: Date.new(2010, 1, 1),
                         contact_info: { "emergency_contact_number" => "8888 8888" }, identity_document: "C123456", event_attendance: :confirmada)
    @juan.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
    @juan.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    Membership.create!(associable: company, participant: @maria, role: :consejero)
    pedro = Participant.create!(first_name: "Pedro", last_name: "Solís", age: 30, stake: "las_americas", shirt_number: "m",
                                gender: "H", rol: :consejero)
    Membership.create!(associable: company, participant: pedro, role: :consejero)
    [ @maria, pedro ].each_with_index do |person, index|
      User.create!(email_address: "listo#{index}@fsy.com", password: "Listo1234!", participant: person, first_signed_in_at: Time.current)
    end
    sign_in_as(users(:one))

    get event_readiness_path
    assert_select "[data-readiness-summary][data-readiness-total='0']", text: /Todo listo para el FSY/
    assert_select "[data-readiness-summary]", text: /12 de 12/
    assert_select "[data-readiness-row] a", 0
    assert_select "[data-readiness-row='sin_cuarto']", text: /Todos los jóvenes tienen cuarto/

    travel_to(BEFORE_EVENT) { get dashboard_path }
    assert_select "a[data-event-readiness][data-readiness-total='0'][href=?]", event_readiness_path, text: /Todo listo para el FSY/
    assert_select "[data-readiness-group]", 0
  end

  test "it is for directors, coordinators and the logistics director, not the rest of the staff" do
    %i[director coordinador director_logistica].each_with_index do |rol, index|
      sign_in_with_role(rol, "prep#{index}@fsy.com")
      travel_to(BEFORE_EVENT) { get dashboard_path }
      assert_select "[data-event-readiness]", 1, "#{rol} should see it"
      get event_readiness_path
      assert_response :success
    end

    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: @maria))
    travel_to(BEFORE_EVENT) { get dashboard_path }
    assert_select "[data-event-readiness]", 0
    get event_readiness_path
    assert_redirected_to dashboard_path
  end

  test "it leaves the home once the week is over" do
    sign_in_as(users(:one))
    travel_to(Rails.configuration.x.agenda_end_on + 1.day) { get dashboard_path }

    assert_select "[data-event-readiness]", 0
  end

  test "with the companies closed the logistics director gets the counts without the lists" do
    CompanyReveal.close!
    company = Company.create!(number: 5)
    sign_in_with_role(:director_logistica, "logi@fsy.com")

    get event_readiness_path
    assert_select "[data-readiness-row='sin_compania'][data-readiness-count='1']"
    assert_select "[data-readiness-row='sin_compania'] a", 0
    assert_select "[data-readiness-row='consejero_H'][data-readiness-count='1']"
    assert_select "[data-readiness-companies]", 0
    assert_not_includes response.body, company_path(company)
  end

  test "the jóvenes list filters by what's missing" do
    other = Participant.create!(first_name: "Luis", last_name: "Mena", age: 15, stake: "las_americas", shirt_number: "m",
                                gender: "H", rol: :joven, room: "101", emergency_contact_number: "8888 8888")
    @juan.update_columns(room: nil)
    sign_in_as(users(:one))

    get participants_path(pendiente: "sin_cuarto")
    assert_includes response.body, @juan.full_name
    assert_not_includes response.body, other.full_name
    assert_select "[data-active-filter='pendiente']", text: /Sin cuarto/

    get participants_path(pendiente: "sin_emergencia")
    assert_includes response.body, @juan.full_name
    assert_not_includes response.body, other.full_name
  end

  test "the jóvenes list filters by each document on its own" do
    @juan.update_columns(identity_document: nil)
    ana = Participant.create!(first_name: "Ana", last_name: "Mena", age: 15, stake: "las_americas", shirt_number: "m",
                              gender: "M", rol: :joven, identity_document: "C123456")
    file = { io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png" }
    @juan.signed_authorization.attach(file)
    ana.signed_registration_form.attach(file.merge(io: file_fixture("tiny.png").open))
    sign_in_as(users(:one))

    { "sin_identificacion" => [ @juan ], "sin_formulario" => [ @juan ], "sin_autorizacion" => [ ana ],
      "sin_documentos" => [ @juan, ana ] }.each do |key, expected|
      get participants_path(pendiente: key)
      [ @juan, ana ].each { |joven| assert_equal expected.include?(joven), response.body.include?(joven.full_name), "#{key}: #{joven.first_name}" }
      assert_select "[data-active-filter='pendiente']", text: /#{Participant::JOVEN_PENDING_FILTERS[key]}/
      assert_select "select[name='pendiente'] optgroup[label='Documentos y permisos'] option[selected][value='#{key}']"
    end

    @juan.identity_document_photo.attach(file.merge(io: file_fixture("tiny.png").open))
    assert_not_includes Participant.by_pending("sin_identificacion"), @juan
    assert_not_includes Participant.jovenes.where(id: ana).by_pending("sin_documentos"), @juan
  end

  test "the staff list filters by account, only for who manages accounts" do
    User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: @maria)
    lead = Participant.create!(first_name: "Pedro", last_name: "Solís", age: 30, stake: "las_americas", shirt_number: "m",
                               gender: "H", rol: :consejero)
    sign_in_as(users(:one))

    get staff_participants_path(pendiente: "sin_entrar")
    assert_includes response.body, @maria.full_name
    assert_not_includes response.body, lead.full_name

    get staff_participants_path(pendiente: "sin_cuenta")
    assert_includes response.body, lead.full_name
    assert_not_includes response.body, @maria.full_name

    area = LogisticsArea.create!(name: "Cocina")
    cook = Participant.create!(first_name: "Rosa", last_name: "Paz", age: 30, stake: "las_americas", shirt_number: "m",
                               gender: "M", rol: :logistica, logistics_area: area)
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Cocina123!", participant: cook))
    get staff_participants_path(pendiente: "sin_cuenta")
    assert_includes response.body, @maria.full_name
    assert_select "select[name='pendiente']", 0
  end

  test "printing the list gives a PDF of everyone matching its filters" do
    sign_in_as(users(:one))

    get participants_path
    assert_select "a[data-print-list='jovenes'][href=?]", participants_path(format: :pdf)

    get participants_path(format: :pdf, stake: "bello_horizonte", care: "diet")
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/inline; filename="jovenes-/, response.headers["Content-Disposition"])

    get staff_participants_path(format: :pdf, pendiente: "sin_cuenta")
    assert_response :success
    assert_equal "application/pdf", response.media_type
  end

  test "the printed list names the filters and adds the diet when filtering by it" do
    @juan.update_columns(medical_info: { "diet" => "Sin gluten" })
    report = ParticipantListReport.new(Participant.jovenes.by_care("diet"), staff: false, care: "diet",
                                       filters: [ "Con dieta especial" ])

    assert_equal [ "Nombre", "Estaca / Distrito", "Barrio / Rama", "Edad", "Género", "Compañía", "Cuarto", "Dieta" ], report.send(:headers)
    assert_equal "Sin gluten", report.send(:row_for, @juan).last
    assert_includes report.send(:subtitle), "Con dieta especial"
    assert report.render.start_with?("%PDF")

    staff = ParticipantListReport.new(Participant.staff, staff: true)
    assert_equal "Rol", staff.send(:headers)[3]
    assert_equal staff.send(:headers).size, staff.send(:row_for, @maria).size
  end
end
