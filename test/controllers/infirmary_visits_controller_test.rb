require "test_helper"

class InfirmaryVisitsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company = Company.create!(number: 3, auxiliar_company: @branch)
    @other = Company.create!(number: 4)
    @juan = participants(:juan).tap { |joven| joven.update!(company: @company, medical_information: "Alérgico a la penicilina") }
    @pedro = person("Pedro", "joven", "H", company: @other)

    @counselor = person("Carlos", "consejero", "H")
    @company.memberships.create!(participant: @counselor)
    @auxiliar = person("Laura", "auxiliar", "M")
    @branch.memberships.create!(participant: @auxiliar)
    @nurse = person("Patricia", "logistica", "M", logistics_area: LogisticsArea.create!(name: "Enfermería", nursing: true))
    @registrar = person("Rita", "logistica", "M", logistics_area: LogisticsArea.create!(name: "Registro", checkin: true))
    @director = person("Dir", "director", "H")
  end

  test "all the staff sees the board; jovenes don't" do
    InfirmaryVisit.admit_directly(@juan, by: @nurse, reason: "fiebre", detail: "38.4 y dolor de garganta").start
    sign_in_as account(@registrar)

    get infirmary_visits_path
    assert_response :success
    assert_select "[data-infirmary-visit='#{@juan.id}'][data-infirmary-status=adentro]", text: /Fiebre/
    assert_select "[data-infirmary-visit='#{@juan.id}'] [data-infirmary-flag=medical_information]", text: /penicilina/
    assert_select "[data-infirmary-detail]", 0, "the detail is only for those who read the chart"
    assert_select "[data-infirmary-action]", 0, "a registrar neither admits nor discharges"
    assert_select "nav a[href='#{infirmary_visits_path}']", text: /Enfermería/

    sign_out
    sign_in_as account(@pedro)
    get infirmary_visits_path
    assert_redirected_to dashboard_path
  end

  test "who passed through goes from today to every day with a switch, not tabs that widened the phone" do
    sign_in_as account(@nurse)

    get infirmary_visits_path
    assert_select "[data-infirmary-section=pasaron] a[role=switch][aria-checked=true][href='#{infirmary_visits_path(periodo: "todas")}']", text: /Solo hoy/
    assert_select "[data-infirmary-section=pasaron] nav", 0

    get infirmary_visits_path(periodo: "todas")
    assert_select "[data-infirmary-section=pasaron] a[role=switch][aria-checked=false][href='#{infirmary_visits_path}']"
  end

  test "a counselor only announces their own jovenes, and nursing confirms the arrival" do
    sign_in_as account(@counselor)

    get new_infirmary_visit_path(q: "juan perez")
    assert_select "[data-infirmary-result='#{@juan.id}']"
    get new_infirmary_visit_path(q: "pedro")
    assert_select "[data-infirmary-no-results]"

    assert_no_difference -> { Alert.count } do
      post infirmary_visits_path(participant_id: @juan.id), params: { infirmary_visit: { reason: "malestar", reason_detail: "Mareo" } }
    end
    visit = InfirmaryVisit.last
    assert_redirected_to infirmary_chart_path(@juan)
    assert visit.en_camino?
    assert_equal "Carlos Prueba", visit.announced_by_name
    assert_equal "Avisó que lleva a Juan Pérez a enfermería (malestar)", AuditLog.enfermeria.last.summary

    assert_no_difference -> { InfirmaryVisit.count } do
      post infirmary_visits_path(participant_id: @pedro.id), params: { infirmary_visit: { reason: "fiebre" } }
    end
    patch admit_infirmary_visit_path(visit)
    assert visit.reload.en_camino?, "a counselor can't confirm their own notice"

    sign_out
    sign_in_as account(@nurse)
    get infirmary_visits_path
    assert_select "[data-infirmary-visit='#{@juan.id}'][data-infirmary-status=en_camino] [data-infirmary-action=confirmar]"
    assert_difference -> { Alert.count }, 1 do
      patch admit_infirmary_visit_path(visit)
    end
    assert visit.reload.adentro?
    assert_equal [ @counselor.id, @auxiliar.id ].sort, Alert.last.recipient_ids.sort
  end

  test "the counselor can take back a notice that hasn't arrived" do
    visit = InfirmaryVisit.announce(@juan, by: @counselor, reason: "fiebre").tap(&:start)
    sign_in_as account(@counselor)

    delete infirmary_visit_path(visit)
    assert_redirected_to infirmary_visits_path
    assert_not InfirmaryVisit.exists?(visit.id)
  end

  test "nursing admits, writes the chart and discharges" do
    sign_in_as account(@nurse)

    post infirmary_visits_path(participant_id: @pedro.id), params: { infirmary_visit: { reason: "lesion", reason_detail: "Tobillo" } }
    visit = InfirmaryVisit.last
    assert visit.adentro?
    assert_equal "Patricia Prueba", visit.admitted_by_name

    post infirmary_visit_notes_path(visit), params: { infirmary_note: { temperature: "37.2", heart_rate: "88" } }
    assert_redirected_to infirmary_chart_path(@pedro, anchor: "visita-#{visit.id}")
    assert_equal({ "temperature" => "37.2", "heart_rate" => "88" }, visit.notes.last.vitals)

    post infirmary_visit_notes_path(visit), params: { infirmary_note: { medication: "true", body: "Ibuprofeno 400 mg" } }
    assert visit.notes.last.medication?
    assert_equal "Agregó un medicamento a la ficha de enfermería de Pedro Prueba", AuditLog.enfermeria.last.summary

    post infirmary_visit_notes_path(visit), params: { infirmary_note: { body: " " } }
    assert_response :unprocessable_entity
    assert_select "[data-infirmary-note-errors]", text: /escribe la nota o anota algún signo vital/

    patch discharge_infirmary_visit_path(visit), params: { disposition: "regreso", discharge_notes: "Hielo cada 2 horas" }
    assert visit.reload.alta?
    assert_equal "Dio de alta a Pedro Prueba de enfermería: volvió a su compañía", AuditLog.enfermeria.last.summary
  end

  test "nursing finds jovenes and staff while typing, and admits a staff member" do
    sign_in_as account(@nurse)

    get new_infirmary_visit_path
    assert_select "form[data-controller=auto-submit][data-turbo-frame=infirmary_results] input[name=q][data-action='input->auto-submit#typed']"
    get new_infirmary_visit_path(q: "carlos"), headers: { "Turbo-Frame" => "infirmary_results" }
    assert_select "turbo-frame#infirmary_results [data-infirmary-result='#{@counselor.id}']", text: /Consejero.*Staff/m
    get new_infirmary_visit_path(q: "juan perez")
    assert_select "[data-infirmary-result='#{@juan.id}']", text: /Joven/

    post infirmary_visits_path(participant_id: @counselor.id), params: { infirmary_visit: { reason: "fiebre", reason_detail: "39 grados" } }
    assert_redirected_to infirmary_chart_path(@counselor)
    follow_redirect!
    assert_select "[data-infirmary-chart-visit=adentro]"
    assert_select "dialog", text: /Volvió a sus actividades/
    get participant_path(@counselor)
    assert_select "[data-profile-infirmary=adentro]"
    get infirmary_visits_path
    assert_select "[data-infirmary-visit='#{@counselor.id}']", text: /Consejero/
  end

  test "carers can't take staff, and a staff member's notes are only for nursing and the director" do
    InfirmaryVisit.admit_directly(@counselor, by: @nurse, reason: "fiebre", detail: "Garganta roja").start

    sign_in_as account(@auxiliar)
    get new_infirmary_visit_path(q: "carlos")
    assert_select "[data-infirmary-no-results]"
    assert_no_difference -> { InfirmaryVisit.count } do
      post infirmary_visits_path(participant_id: @registrar.id), params: { infirmary_visit: { reason: "fiebre" } }
    end
    get infirmary_chart_path(@counselor)
    assert_select "[data-infirmary-notes-locked]", text: /enfermería y la dirección/
    assert_no_match(/Garganta roja/, response.body)

    sign_in_as account(@director)
    get infirmary_chart_path(@counselor)
    assert_match(/Garganta roja/, response.body)
  end

  test "nursing gives a medicine from the infirmary inventory and it comes out of the stock" do
    pharmacy = Inventory.create!(name: "Medicamentos", infirmary: true, icon: "package", color: "primary")
    paracetamol = pharmacy.items.create!(name: "Acetaminofén 500 mg", unit: "tabletas")
    paracetamol.adjust!(delta: 10, participant: @nurse, reason: :inicial)
    visit = InfirmaryVisit.admit_directly(@juan, by: @nurse, reason: "fiebre").tap(&:start)
    sign_in_as account(@nurse)

    get infirmary_chart_path(@juan)
    assert_select "[data-medicine-option='#{paracetamol.code}']", text: /10 tabletas/

    post infirmary_visit_notes_path(visit), params: { infirmary_note: { medication: "true", body: "Con agua",
                                                                       doses: [ { item_id: paracetamol.id, quantity: "2" } ] } }
    assert_equal 8, paracetamol.reload.quantity
    assert_equal "Agregó un medicamento (Acetaminofén 500 mg × 2 tabletas) a la ficha de enfermería de Juan Pérez", AuditLog.enfermeria.last.summary

    post infirmary_visit_notes_path(visit), params: { infirmary_note: { medication: "true", doses: [ { item_id: paracetamol.id, quantity: "50" } ] } }
    assert_response :unprocessable_entity
    assert_select "[data-infirmary-note-errors]", text: /pides 50 y en el inventario hay 8/
    assert_select "[data-dose-row][data-id='#{paracetamol.id}'] input[data-field=quantity][value='50']", 1, "what was chosen stays in the form"
    assert_equal 8, paracetamol.reload.quantity

    get infirmary_chart_path(@juan)
    assert_select "[data-infirmary-note=medicamento] [data-dose='Acetaminofén 500 mg × 2 tabletas']"
  end

  test "the clinical notes are read by nursing, the joven's carers and the director, not by the rest of the staff" do
    visit = InfirmaryVisit.admit_directly(@juan, by: @nurse, reason: "fiebre", detail: "Garganta roja").tap(&:start)
    visit.notes.create!(medication: true, body: "Acetaminofén 500 mg", author: @nurse, author_name: "Patricia Prueba")

    [ @counselor, @auxiliar, @director, @nurse ].each do |reader|
      sign_in_as account(reader)
      get infirmary_chart_path(@juan)
      assert_select "[data-infirmary-note=medicamento]", { text: /Acetaminofén/ }, "#{reader.role_label} reads the notes"
      sign_out
    end

    sign_in_as account(@registrar)
    get infirmary_chart_path(@juan)
    assert_response :success
    assert_select "[data-infirmary-notes-locked]"
    assert_no_match(/Acetaminofén|Garganta roja/, response.body)
  end

  test "only nursing writes the chart" do
    visit = InfirmaryVisit.admit_directly(@juan, by: @nurse, reason: "fiebre").tap(&:start)
    sign_in_as account(@counselor)

    assert_no_difference -> { InfirmaryNote.count } do
      post infirmary_visit_notes_path(visit), params: { infirmary_note: { body: "Hola" } }
    end
    patch discharge_infirmary_visit_path(visit), params: { disposition: "casa" }
    assert visit.reload.adentro?
  end

  test "night attendance marks who is still in the infirmary as absent" do
    InfirmaryVisit.admit_directly(@juan, by: @nurse, reason: "fiebre").start
    sign_in_as account(@counselor)

    get company_night_attendance_path(@company, genero: "H")
    assert_select "[data-night-joven='#{@juan.id}'][data-night-infirmary][data-state=ausente]"
    assert_select "[data-night-joven='#{@juan.id}'] input[name='marks[#{@juan.id}][absence_reason]'][value=enfermeria]"
  end

  test "the emotional information is read like the clinical notes: carers, nursing and the director" do
    @juan.update!(emotional_information: "Ansiedad en lugares con mucha gente")

    sign_in_as account(@counselor)
    get participant_path(@juan)
    assert_select "[data-emotional-information]", text: /Ansiedad/

    sign_in_as account(@registrar)
    get participant_path(@juan)
    assert_select "[data-emotional-information]", 0
    assert_not_includes response.body, "Ansiedad"
  end

  test "a counselor's entry says in the chart who got the notice and how" do
    PushSubscription.register!(user: account(@auxiliar), endpoint: "https://push.example/1", p256dh: "k", auth: "a")
    partner = person("Ana", "consejero", "M")
    @company.memberships.create!(participant: partner)
    account(person("Celia", "coordinador", "M"))
    sign_in_as account(@nurse)

    post infirmary_visits_path, params: { participant_id: @counselor.id, infirmary_visit: { reason: "fiebre" } }
    follow_redirect!

    assert_select "[data-infirmary-notified] p", text: /Se avisó al teléfono de:\s+Laura Prueba/
    assert_select "[data-infirmary-notified] p", text: /Solo lo ven al abrir la app:\s+Celia Prueba/
    assert_select "[data-infirmary-notified] p", text: /no tienen cuenta:\s+Ana Prueba/
  end

  private
    def person(name, rol, gender, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, **attrs)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
