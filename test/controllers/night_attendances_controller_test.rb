require "test_helper"

class NightAttendancesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company = Company.create!(number: 3, auxiliar_company: @branch)
    @other = Company.create!(number: 4, auxiliar_company: @branch)
    @juan = participants(:juan).tap { |joven| joven.update!(company: @company) }
    @ana = person("Ana", "joven", "M", company: @company)

    @counselor = person("Carlos", "consejero", "H")
    @company.memberships.create!(participant: @counselor)
    @director = person("Dir", "director", "M")
    travel_to Time.zone.local(2027, 1, 11, 21)
  end

  test "the male counselor takes the men's list of his company, and only that one" do
    sign_in_as account(@counselor)

    get company_night_attendance_path(@company)
    assert_response :success
    assert_select "[data-night-joven='#{@juan.id}'] [data-night-toggle]"
    assert_select "[data-night-joven='#{@ana.id}']", 0

    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "presente" } } }
    assert_redirected_to company_night_attendance_path(@company, genero: "H")
    list = NightAttendance.find_by!(company: @company, night_on: Date.new(2027, 1, 11), gender: "H")
    assert_equal "Carlos Prueba", list.taken_by_name
    assert_equal "Pasó el conteo de Compañía 3 (hombres): 1 presente y 0 ausentes", AuditLog.asistencia.last.summary

    assert_no_difference -> { NightAttendance.count } do
      patch company_night_attendance_path(@company, genero: "M"), params: { marks: { @ana.id => { status: "presente" } } }
    end
    get company_night_attendance_path(@company, genero: "M")
    assert_select "[data-night-toggle]", 0
  end

  test "a sent report is locked, and modifying it needs a reason that coordination and direction receive" do
    sign_in_as account(@counselor)
    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "presente" } } }
    assert_equal "Reporte enviado.", flash[:notice]

    get company_night_attendance_path(@company, genero: "H")
    assert_select "[data-night-status=confirmada]", text: /Reporte enviado/
    assert_select "form[data-night-locked] fieldset[disabled] [data-night-toggle]"
    assert_select "[data-night-falta][hidden]"
    assert_select "button[type=submit][hidden]", text: /Enviar corrección/
    assert_select "[data-night-modify]:not([hidden])", text: /Modificar/
    assert_select "dialog textarea[name=modification_reason]"

    absent = { marks: { @juan.id => { status: "ausente", absence_reason: "otro", absence_detail: "Con sus papás" } } }
    assert_no_difference -> { Alert.count } do
      patch company_night_attendance_path(@company, genero: "H"), params: absent
    end
    assert_equal "Para modificar el reporte escribe el motivo.", flash[:alert]
    assert NightAttendance.last.mark_for(@juan).presente?

    assert_difference -> { Alert.count }, 1 do
      patch company_night_attendance_path(@company, genero: "H"), params: absent.merge(modification_reason: "  Sus papás lo recogieron  ")
    end
    assert_equal "Reporte modificado. Se avisó a coordinación y dirección.", flash[:notice]
    assert NightAttendance.last.mark_for(@juan).ausente?
    alert = Alert.find_by!(title: "Conteo modificado: Compañía 3 (hombres)")
    assert_equal %w[coordinador director], alert.target_roles
    assert alert.audience_por_roles?
    assert_includes alert.body, "Carlos Prueba modificó el conteo de Compañía 3 (hombres)."
    assert_includes alert.body, "Motivo: Sus papás lo recogieron"
    assert_includes alert.body, "Ausentes: Juan"
    assert_equal "Corrigió el conteo de Compañía 3 (hombres): 0 presentes y 1 ausente. Motivo: Sus papás lo recogieron",
                 AuditLog.asistencia.find_by!(action: "updated").summary
  end

  test "modifying without changing anything saves nothing nor alerts" do
    sign_in_as account(@counselor)
    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "presente" } } }
    sent_at = NightAttendance.last.confirmed_at

    travel 5.minutes
    assert_no_difference [ "Alert.count", "AuditLog.count" ] do
      patch company_night_attendance_path(@company, genero: "H"),
            params: { modification_reason: "Revisé", marks: { @juan.id => { status: "presente" } } }
    end
    assert_equal "No cambiaste nada: el reporte sigue como se envió.", flash[:notice]
    assert_equal sent_at, NightAttendance.last.confirmed_at
  end

  test "an invalid modification comes back open with its reason" do
    sign_in_as account(@counselor)
    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "presente" } } }

    assert_no_difference -> { Alert.count } do
      patch company_night_attendance_path(@company, genero: "H"),
            params: { modification_reason: "Se fue", marks: { @juan.id => { status: "ausente", absence_reason: "otro" } } }
    end
    assert_response :unprocessable_entity
    assert_select "form[data-night-locked]", 0
    assert_select "fieldset:not([disabled]) [data-night-toggle]"
    assert_select "[data-night-modifying]:not([hidden])", text: /Se fue/
    assert_select "textarea[name=modification_reason]", text: "Se fue"
    assert NightAttendance.last.mark_for(@juan).presente?
  end

  test "a counselor can't open another company nor the panel" do
    sign_in_as account(@counselor)

    get company_night_attendance_path(@other)
    assert_redirected_to dashboard_path
    get night_attendances_path
    assert_redirected_to dashboard_path
  end

  test "the auxiliar of the same gender takes the list when the counselor is missing" do
    auxiliar = person("Laura", "auxiliar", "M")
    @branch.memberships.create!(participant: auxiliar)
    sign_in_as account(auxiliar)

    get company_night_attendance_path(@company)
    assert_select "[data-night-joven='#{@ana.id}'] [data-night-toggle]"

    patch company_night_attendance_path(@company, genero: "M"),
          params: { marks: { @ana.id => { status: "ausente", absence_reason: "enfermeria" } } }
    assert NightAttendance.find_by!(company: @company, gender: "M").mark_for(@ana).ausente?

    get night_attendances_path
    assert_response :success
  end

  test "an auxiliar's panel has only their branch, unless they were given the general one, which only looks" do
    outside = Company.create!(number: 9, auxiliar_company: AuxiliarCompany.create!(name: "Auxiliar Beta"))
    person("Lucía", "joven", "M", company: outside)
    auxiliar = person("Laura", "auxiliar", "M")
    @branch.memberships.create!(participant: auxiliar)
    user = account(auxiliar)
    sign_in_as user

    get night_attendances_path
    assert_select "[data-night-company='3']"
    assert_select "[data-night-company='9']", 0
    assert_select "[data-figure=pendientes]", text: "2"
    get company_night_attendance_path(@company, genero: "H")
    assert_response :success, "the men's list of their own branch opens to look"
    assert_select "[data-night-toggle]", 0
    get company_night_attendance_path(outside)
    assert_redirected_to dashboard_path

    user.update!(night_panel_access_granted: true)
    get night_attendances_path
    assert_select "[data-night-company='3']"
    assert_select "[data-night-company='9']"
    assert_select "[data-figure=pendientes]", text: "3"
    get company_night_attendance_path(outside, genero: "M")
    assert_response :success
    assert_select "[data-night-toggle]", 0

    auxiliar.update!(rol: "logistica")
    refute user.reload.general_night_attendance_viewer?, "the permission is only for a coordinador auxiliar"
  end

  test "a list can't be confirmed with someone unmarked or an absence without its reason" do
    sign_in_as account(@counselor)

    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "ausente", absence_reason: "otro" } } }
    assert_response :unprocessable_entity
    assert_select "[data-night-errors]", text: /escribe el motivo/
    assert_equal 0, NightAttendance.count
  end

  test "the panel shows who took their list and who is missing" do
    NightAttendance.new(company: @company, night_on: Date.new(2027, 1, 11), gender: "H")
                   .record({ @juan.id => { status: "ausente", absence_reason: "otro", absence_detail: "Con sus papás" } }, taken_by: @counselor)
    sign_in_as account(@director)

    get night_attendances_path
    assert_response :success
    assert_select "[data-night-list='3-H'][data-night-list-status=ausentes]", text: /1 falta/
    assert_select "[data-night-list='3-M'][data-night-list-status=pendiente]", text: /Sin pasar/
    assert_select "[data-night-missing]", 0, "who is missing is inside the list, not on the card"

    get company_night_attendance_path(@company, genero: "H")
    assert_select "[data-night-joven='#{@juan.id}']", text: /Ausente · Con sus papás/
    assert_select "[data-night-toggle]", { minimum: 1 }, "full access may take any list tonight"
  end

  test "the superadmin takes any list, on the test night before the event and during it" do
    travel_to Time.zone.local(2026, 10, 5, 20)
    sign_in_as users(:one)

    get night_attendances_path
    assert_select "[data-night-pager='2026-10-05']"
    assert_select "[data-day-pager=previous]", 0
    assert_select "a[data-day-pager=next][href='#{night_attendances_path(noche: "2027-01-11")}']"
    assert_select "[data-night-window]", 0, "tonight's lists are open"

    patch company_night_attendance_path(@company, genero: "M"), params: { marks: { @ana.id => { status: "presente" } } }
    assert_equal "Administrador del sistema", NightAttendance.find_by!(company: @company, gender: "M").taken_by_name

    travel_to Time.zone.local(2027, 1, 12, 21)
    sign_in_as users(:one)
    get company_night_attendance_path(@company, genero: "H")
    assert_response :success
    assert_select "[data-night-toggle]", { minimum: 1 }, "full access takes any list tonight"
    get night_attendances_path
    assert_select "[data-night-pager='2027-01-12']"
    get night_attendances_path(noche: "2027-01-15")
    assert_select "[data-day-pager=next]", 0, "the last night of the event"
    assert_select "[data-night-window=por_venir]", text: /se abren el viernes 15 de enero/
  end

  test "opened from the panel, the company's profile and its list go back to the panel" do
    sign_in_as account(@director)
    panel = night_attendances_path(noche: "2027-01-11")

    get company_path(@company, volver: panel)
    assert_select "a[title='Volver a Conteo'][href='#{panel}']"
    assert_select "a", text: /Gafetes/, count: 0
    assert_select "a[href^='#{company_night_attendance_path(@company)}']", text: /Conteo/

    get company_night_attendance_path(@company, genero: "H", volver: panel)
    assert_select "a[title='Volver a Conteo'][href='#{panel}']"
  end

  test "past nights are read-only" do
    sign_in_as account(@counselor)

    get company_night_attendance_path(@company, noche: "2027-01-10")
    assert_select "[data-night-toggle]", 0
    assert_select "[data-night-window=cerrada]", text: /ya cerró/

    get company_night_attendance_path(@company, noche: "2027-01-12")
    assert_select "[data-night-toggle]", 0, "nor can tomorrow's be taken ahead"
    assert_select "[data-night-window=por_venir]"
    assert_select "[data-night-status]", 0
  end

  private
    def person(name, rol, gender, company: nil)
      Participant.create!(first_name: name, last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, company: company)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
