require "test_helper"

class CompanyRevealTest < ActionDispatch::IntegrationTest
  setup do
    CompanyReveal.close!
    @company = Company.create!(number: 12, nickname: "Los Valientes", dining_hall: :salon_las_americas)
    participants(:juan).update!(company: @company)
    Membership.create!(associable: @company, participant: participants(:maria))
    @partner = Participant.create!(first_name: "José", last_name: "Martínez", age: 27, gender: "H", rol: "consejero",
                                   stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "l")
    Membership.create!(associable: @company, participant: @partner)
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  test "with the companies closed the counselor sees theirs in figures, without a single name" do
    sign_in_as(@counselor)
    get company_path(@company)

    assert_response :success
    assert_select "[data-company-hidden]"
    assert_select "[data-companion]", text: /Ya está asignado/
    assert_select "[data-company-stakes]", text: /Estaca Bello Horizonte/
    assert_select "[data-company-stakes]", text: /Barrio La Rotonda/
    assert_select "[data-summary-card='jovenes']", text: /1/
    assert_select "[data-summary-card='comedor']", text: /Salón Las Américas/
    assert_select "[data-summary-card]", 2
    assert_not_includes response.body, "Juan"
    assert_not_includes response.body, "José Martínez"
  end

  test "with the companies closed the counselor knows they have a company, but not its number" do
    sign_in_as(@counselor)

    get company_path(@company)
    assert_select "h1", text: "Mi compañía"
    assert_not_includes response.body, "Compañía 12"
    assert_not_includes response.body, "Los Valientes"

    get myprofile_participants_path
    assert_response :success
    assert_includes response.body, "Ya asignada"
    assert_not_includes response.body, "Compañía 12"

    get participant_qr_path(participants(:maria))
    assert_response :success
    assert_includes response.body, "Compañía ya asignada"
    assert_not_includes response.body, "Compañía 12"
  end

  test "with the companies closed the counselor can't find their number by trying addresses" do
    auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    sign_in_as(@counselor)

    get "/companias/12"
    assert_response :not_found
    get "/companias/12-los-valientes"
    assert_response :not_found
    get "/companias-auxiliares/auxiliar-alfa"
    assert_response :not_found
    get company_path(@company)
    assert_select "h1", text: "Mi compañía"
    assert_equal "/companias/#{@company.id}", request.path

    CompanyReveal.open!
    get "/companias/#{@company.id}"
    assert_redirected_to "/companias/12-los-valientes"
    get "/companias-auxiliares/#{auxiliar_company.id}"
    assert_redirected_to "/companias-auxiliares/auxiliar-alfa"
  end

  test "with the companies closed the rest of the staff doesn't see a counselor's company number either" do
    area = LogisticsArea.create!(name: "Tecnología")
    logistics = Participant.create!(first_name: "Sergio", last_name: "Prueba", age: 30, gender: "H", rol: "logistica",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", logistics_area: area)
    sign_in_as(User.create!(email_address: "sergio@fsy.com", password: "Logistica1!", participant: logistics))

    [ participant_path(@partner), staff_participants_path, search_path(q: "José") ].each do |path|
      get path
      assert_response :success
      assert_not_includes response.body, "Compañía 12", "#{path} no debería mostrar el número"
    end
    get participant_path(@partner)
    assert_includes response.body, "Ya asignada"

    CompanyReveal.open!
    get participant_path(@partner)
    assert_includes response.body, "Compañía 12"
  end

  test "with the companies closed the counselor can't reach them through infirmary, trainings, assignments or QRs" do
    sign_in_as(@counselor)
    training = Training.create!(name: "Primera capacitación", held_on: Date.current)

    [ infirmary_visits_path, new_infirmary_visit_path(q: "Juan"), infirmary_chart_path(participants(:juan)),
      agenda_trainings_path, agenda_training_path(training), trainings_reports_path(training: training.id),
      new_participant_assignment_path(participants(:juan)), new_participant_assignment_path(@partner) ].each do |path|
      get path
      assert_redirected_to my_company_path, "#{path} debería estar cerrado"
    end

    get participant_qr_path(participants(:juan))
    assert_response :forbidden
    get participant_qr_path(participants(:maria))
    assert_response :success

    get agenda_path
    assert_select "a[href='#{agenda_trainings_path}']", false
    get dashboard_path
    assert_not_includes css_select("nav a, dialog[data-dialog-name='mas'] a").map { |link| link.text.squish }, "Enfermería"
  end

  test "with the companies closed infirmary stays with whoever runs it" do
    area = LogisticsArea.create!(name: "Salud", nursing: true)
    nurse = Participant.create!(first_name: "Marta", last_name: "Ruiz", age: 40, gender: "M", rol: "logistica",
                                stake: "bello_horizonte", shirt_number: "m", logistics_area: area)
    sign_in_as(User.create!(email_address: "marta@fsy.com", password: "Enfermera1!", participant: nurse))

    get infirmary_visits_path
    assert_response :success
    get infirmary_chart_path(participants(:juan))
    assert_response :success
  end

  test "with the companies closed the counselor can't reach their jóvenes or partner by another door" do
    sign_in_as(@counselor)

    [ participants_path, staff_participants_path, participant_path(participants(:juan)), participant_path(@partner),
      companies_path, company_night_attendance_path(@company), search_path(q: "Juan"), scan_path ].each do |path|
      get path
      assert_redirected_to my_company_path, "#{path} debería estar cerrado"
    end

    get participant_path(participants(:maria))
    assert_response :success

    get dashboard_path
    nav = css_select("nav a, dialog[data-dialog-name='mas'] a").map { |link| link.text.squish }
    assert_not_includes nav, "Jóvenes"
    assert_includes nav, "Organigrama"
    assert_not_includes nav, "Escanear gafete"
  end

  test "with the companies closed the counselor's organigrama shows only the top: no companies nor counselors" do
    auxiliar_company = AuxiliarCompany.create!(name: "Rama Norte")
    @company.update!(auxiliar_company: auxiliar_company)
    sign_in_as(@counselor)

    get organigrama_path(scope: "todo")
    assert_response :success
    assert_select "[data-org-view]", false
    assert_select "[data-node='coordinacion']"
    assert_select "[data-node='auxiliar']", text: /Rama Norte/
    assert_select "[data-company-id]", false
    assert_select "a[href^='#{auxiliar_company_path(auxiliar_company)}']", false
    assert_select "[data-org-branches-target='toggleAllButton']", false
    assert_not_includes response.body, "Compañía 12"
    assert_not_includes response.body, "José Martínez"
  end

  test "«Mi compañía» takes the counselor to their own company" do
    sign_in_as(@counselor)
    get my_company_path

    assert_redirected_to company_path(@company, volver: dashboard_path)
  end

  test "direction opens the companies, the counselors get an alert and it stays in Historial" do
    sign_in_as(users(:one))
    get settings_path
    assert_select "#settings-opening [data-company-reveal-state='cerradas']"
    assert_select "#settings-opening form[data-turbo-confirm]"

    assert_difference -> { Alert.where(audience: :por_roles).count } => 1, -> { AuditLog.where(action: "companies_opened").count } => 1 do
      patch company_reveal_settings_path, params: { abrir: "1" }
    end
    assert_redirected_to settings_path(anchor: "settings-opening")
    assert CompanyReveal.open?
    assert_equal [ "consejero" ], Alert.where(audience: :por_roles).last.target_roles

    assert_not CompanyReveal.jovenes_open?
    sign_in_as(@counselor)
    get company_path(@company)
    assert_select "[data-company-hidden]", false
    assert_includes response.body, "José Martínez"
    assert_includes response.body, "Compañía 12"
    assert_select "[data-empty-state='jovenes-locked']"
    assert_not_includes response.body, "Juan Pérez"
    get participant_path(participants(:juan))
    assert_redirected_to my_company_path
    get company_night_attendance_path(@company)
    assert_redirected_to my_company_path

    sign_in_as(users(:one))
    assert_difference -> { Alert.where(audience: :por_roles).count } => 1, -> { AuditLog.where(action: "staff_jovenes_opened").count } => 1 do
      patch jovenes_reveal_settings_path, params: { abrir: "1" }
    end
    assert CompanyReveal.jovenes_open?
    assert_equal %w[consejero], Alert.where(audience: :por_roles).last.target_roles

    sign_in_as(@counselor)
    get participant_path(participants(:juan))
    assert_response :success
    get company_path(@company)
    assert_select "[data-empty-state='jovenes-locked']", false
    assert_includes response.body, "Juan Pérez"
  end

  test "the jóvenes switch waits for the companies, and closing the companies closes it too" do
    sign_in_as(users(:one))
    get settings_path
    assert_select "[data-reveal-switch='jovenes'] [aria-disabled='true']"

    patch jovenes_reveal_settings_path, params: { abrir: "1" }
    assert_redirected_to settings_path(anchor: "settings-opening")
    assert_not CompanyReveal.jovenes_open?

    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    patch company_reveal_settings_path, params: { abrir: "0" }
    assert_not CompanyReveal.jovenes_open?
    CompanyReveal.open!
    assert_not CompanyReveal.jovenes_open?, "reabrir las compañías no reabre los jóvenes"
  end

  test "with everything closed the counselor's menu keeps its options, locked, and they warn instead of opening" do
    sign_in_as(@counselor)
    get dashboard_path

    locked = css_select("dialog[data-dialog-name='mas'] [data-nav-locked]").map { |item| item["data-nav-locked"] }
    assert_equal [ "Escanear gafete", "Conteo", "Enfermería", "Compañías", "Jóvenes", "Staff", "Cuartos" ], locked
    assert_select "nav[aria-label='Navegación principal'] button[data-nav-locked='Staff']"
    assert_select "nav[aria-label='Navegación principal'] button[data-nav-locked='Jóvenes']"
    assert_select "dialog#locked-access-dialog", text: /Dirección abrirá las compañías/
    assert_select "[data-nav-locked='Compañías'][data-locked-access-title-value='Las compañías aún están cerradas']"
  end

  test "with the companies open and the jóvenes closed only the jóvenes stay locked" do
    CompanyReveal.open!
    sign_in_as(@counselor)
    get dashboard_path

    locked = css_select("dialog[data-dialog-name='mas'] [data-nav-locked]").map { |item| item["data-nav-locked"] }
    assert_equal [ "Conteo", "Enfermería", "Jóvenes", "Cuartos" ], locked
    assert_select "[data-nav-locked='Jóvenes'][data-locked-access-title-value='Los jóvenes aún están cerrados']"
    assert_select "dialog[data-dialog-name='mas'] a[href='#{room_map_path}']", 1, "el mapa abre como plano, sin candado"
    assert_select "dialog[data-dialog-name='mas'] a[href='#{scan_path}']"
    assert_select "dialog[data-dialog-name='mas'] a[href='#{companies_path}']"
  end

  test "closing them again sends no alert" do
    CompanyReveal.open!
    sign_in_as(users(:one))

    assert_no_difference -> { Alert.count } do
      patch company_reveal_settings_path, params: { abrir: "0" }
    end
    assert_not CompanyReveal.open?
    assert AuditLog.exists?(action: "companies_closed")
  end

  test "only direction and the coordinators move the switch" do
    sign_in_as(@counselor)
    patch company_reveal_settings_path, params: { abrir: "1" }

    assert_redirected_to settings_path
    assert_not CompanyReveal.open?

    get settings_path
    assert_select "#settings-opening", false
  end

  test "the joven sees their company: counselors by name and companions by first name only" do
    CompanyReveal.open_to_jovenes!
    Participant.create!(first_name: "Valeria", last_name: "Gutiérrez", age: 16, gender: "M", rol: "joven",
                        stake: "las_americas", ward: "las_mercedes", shirt_number: "s", company: @company)
    participants(:juan).update!(room: "214")
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))

    get my_company_path
    assert_response :success
    assert_select "[data-company-nickname]", text: "Los Valientes"
    assert_select "[data-my-counselors]", text: /José Martínez/
    assert_select "[data-my-counselors]", text: /María García/
    assert_select "[data-my-companions]", text: /Valeria G\./
    assert_not_includes css_select("[data-my-companions]").text, "Gutiérrez"
    assert_includes response.body, "Cuarto 214"
    assert_includes response.body, "Salón Las Américas"
  end

  test "a joven without company is told what comes next" do
    CompanyReveal.open_to_jovenes!
    participants(:juan).update!(company: nil)
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))

    get my_company_path
    assert_select "[data-empty-state='no-company']"
  end

  test "with the companies closed logística doesn't see companies nor jóvenes, but keeps its own tools" do
    area = LogisticsArea.create!(name: "Tecnología")
    logistics = Participant.create!(first_name: "Sergio", last_name: "Prueba", age: 30, gender: "H", rol: "logistica",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", logistics_area: area)
    sign_in_as(User.create!(email_address: "sergio@fsy.com", password: "Logistica1!", participant: logistics))

    [ participants_path, participant_path(participants(:juan)), companies_path, company_path(@company), overview_companies_path,
      auxiliar_companies_path, company_night_attendance_path(@company) ].each do |path|
      get path
      assert_redirected_to dashboard_path, "#{path} debería estar cerrado para logística"
    end

    get staff_participants_path
    assert_response :success
    get participant_path(@partner)
    assert_response :success

    get organigrama_path(scope: "todo")
    assert_response :success
    assert_select "[data-org-view]", false
    assert_not_includes response.body, "Compañía 12"

    get search_path(q: "Juan")
    assert_response :success
    assert_not_includes response.body, "Juan Pérez"

    get dashboard_path
    nav = css_select("nav[aria-label='Navegación principal'] a").map { |link| link.text.squish }
    assert_not_includes nav, "Jóvenes"
    assert_not_includes nav, "Compañías"
    assert_includes nav, "Staff"
  end

  test "with everything closed registro still sees every joven with their company, but not the companies" do
    area = LogisticsArea.create!(name: "Registro", checkin: true)
    member = Participant.create!(first_name: "Rita", last_name: "Prueba", age: 30, gender: "M", rol: "logistica",
                                 stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", logistics_area: area)
    @counselor.update!(checkin_access_granted: true)

    [ User.create!(email_address: "rita@fsy.com", password: "Registro1!", participant: member), @counselor ].each do |user|
      sign_in_as(user)

      get participants_path
      assert_response :success
      assert_includes response.body, "Juan"
      get participant_path(participants(:juan))
      assert_response :success
      assert_includes response.body, "Compañía 12"
      assert_select "a[href^='/companias/12']", 0
      [ rooms_path, infirmary_visits_path ].each do |path|
        get path
        assert_response :success, path
      end

      get companies_path
      assert_response :redirect
      get participant_path(@partner)
      assert_not_includes response.body, "Compañía 12"
    end

    sign_in_as(member.user)
    get search_path(q: "Juan")
    assert_includes response.body, "Juan Pérez"
  end

  test "with everything closed the coordinador auxiliar still sees their branch, its companies and jóvenes" do
    auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company.update!(auxiliar_company: auxiliar_company)
    auxiliar = Participant.create!(first_name: "Byron", last_name: "Prueba", age: 30, gender: "H", rol: "auxiliar",
                                   stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
    Membership.create!(associable: auxiliar_company, participant: auxiliar)
    user = User.create!(email_address: "byron@fsy.com", password: "Auxiliar1!", participant: auxiliar)
    assert_not user.company_hidden?
    assert_not user.jovenes_hidden?
    sign_in_as(user)

    [ auxiliar_company_path(auxiliar_company), companies_path, company_path(@company), participants_path,
      participant_path(participants(:juan)), company_night_attendance_path(@company) ].each do |path|
      get path
      assert_response :success, "#{path} debería abrir para el coordinador auxiliar"
    end
    get company_path(@company)
    assert_includes response.body, "Compañía 12"
    assert_includes response.body, "Juan Pérez"

    get dashboard_path
    assert_select "[data-nav-locked]", false
    assert_select "dialog#locked-access-dialog", false
  end

  test "with the companies closed the consejero asistente doesn't see them, and does once they open" do
    assistant = Participant.create!(first_name: "Ana", last_name: "Prueba", age: 24, gender: "M", rol: "consejero_asistente",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
    branch = AuxiliarCompany.create!(name: "Rama Sur")
    @company.update!(auxiliar_company: branch)
    Membership.create!(associable: branch, participant: assistant)
    user = User.create!(email_address: "ana@fsy.com", password: "Asistente1!", participant: assistant)
    assert user.company_hidden?
    sign_in_as(user)

    [ companies_path, company_path(@company), auxiliar_company_path(branch), participants_path, participant_path(participants(:juan)) ].each do |path|
      get path
      assert_redirected_to dashboard_path, "#{path} debería estar cerrado para el consejero asistente"
    end
    get staff_participants_path
    assert_response :success

    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    [ company_path(@company), auxiliar_company_path(branch), participant_path(participants(:juan)), company_night_attendance_path(@company) ].each do |path|
      get path
      follow_redirect! if response.redirect? && response.location.include?("/compan")
      assert_response :success, "#{path} debería abrir para el consejero asistente"
    end
  end

  test "full access sees every company and joven with the companies closed" do
    sign_in_as(users(:one))

    [ participants_path, participant_path(participants(:juan)), companies_path, company_path(@company) ].each do |path|
      get path
      assert_response :success, "#{path} debería abrir para el acceso total"
    end
    assert_select "[data-company-hidden]", false
  end

  test "opening the companies and then the jóvenes gives logística its pages back" do
    CompanyReveal.open!
    logistics = Participant.create!(first_name: "Sergio", last_name: "Prueba", age: 30, gender: "H", rol: "logistica",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
    sign_in_as(User.create!(email_address: "sergio@fsy.com", password: "Logistica1!", participant: logistics))

    [ companies_path, company_path(@company) ].each do |path|
      get path
      assert_response :success, "#{path} debería abrir con las compañías abiertas"
    end
    [ participants_path, participant_path(participants(:juan)) ].each do |path|
      get path
      assert_redirected_to dashboard_path, "#{path} sigue cerrado con los jóvenes cerrados"
    end
    get search_path(q: "Juan")
    assert_not_includes response.body, "Juan Pérez"

    CompanyReveal.open_jovenes!
    [ participants_path, participant_path(participants(:juan)) ].each do |path|
      get path
      assert_response :success, "#{path} debería abrir con los jóvenes abiertos"
    end
    get search_path(q: "Juan")
    assert_includes response.body, "Juan Pérez"
  end
end
