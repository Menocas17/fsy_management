require "test_helper"

class AssignmentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:one))
    @activity = Activity.create!(title: "Servicio comunitario", category: :actividad, location: "La Rotonda",
                                 date: (Rails.configuration.x.event_start_on + 1).to_s, start_time: "10:00", end_time: "12:30")
    @joven = participants(:juan)
  end

  test "assigning an agenda activity shows it on the profile and records it" do
    assert_difference -> { Assignment.count }, 1 do
      post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id, details: "Lleva gorra" } }
    end

    assert_redirected_to participant_path(@joven)
    assert_equal "Asignó «Servicio comunitario» a Juan Pérez", AuditLog.asignaciones.recent.first.summary

    alert = Alert.recent.first
    assert alert.audience_individual?, "the alert goes to that person only"
    assert_equal @joven, alert.recipient
    assert alert.source_asignacion?
    assert_equal "Nueva asignación: Servicio comunitario", alert.title

    get participant_path(@joven)
    assert_select "[data-assignments] [data-assignment-id]", 1
    assert_select "[data-assignments]", text: /Servicio comunitario/
    assert_select "[data-assignments]", text: /Martes 12 de enero/
  end

  test "the form offers the agenda in a picker by day, keeping the select underneath for the form" do
    get new_participant_assignment_path(@joven)

    assert_select "form[data-controller~='assignment-picker'][data-assignment-picker-mode-value=agenda]"
    assert_select "button[data-mode=agenda]", text: /De la agenda/
    assert_select "button[data-mode=otra]", text: /Otra tarea/
    assert_select "select#assignment_activity_id option[value='#{@activity.id}']"
    assert_select "dialog[data-dialog-name=agenda]" do
      assert_select "[role=tab]", Activity.days_for(@joven).count
      assert_select "button[data-action='assignment-picker#pick'][data-activity-id='#{@activity.id}']", text: /Servicio comunitario/
    end
  end

  test "a joven is offered only their own agenda days" do
    sunday = Activity.create!(title: "Capacitación del staff", category: :clase, date: Rails.configuration.x.staff_start_on.to_s,
                              start_time: "09:00", end_time: "10:00")

    get new_participant_assignment_path(@joven)
    assert_select "button[data-action='assignment-picker#pick'][data-activity-id='#{sunday.id}']", false
  end

  test "an assignment outside the agenda keeps its own title, time and place" do
    post participant_assignments_path(@joven), params: {
      assignment: { title: "Primera oración", starts_at: "#{Rails.configuration.x.event_start_on}T06:30", location: "Auditorio", status: "confirmada" }
    }

    assignment = Assignment.last
    assert_not assignment.from_agenda?
    assert assignment.status_confirmada?

    get participant_path(@joven)
    assert_select "[data-assignments]", text: /Primera oración/
    assert_select "[data-assignment-status]", text: "Confirmada"
  end

  test "an assignment without an activity or a title is rejected" do
    assert_no_difference -> { Assignment.count } do
      post participant_assignments_path(@joven), params: { assignment: { details: "Sin título" } }
    end

    assert_response :unprocessable_entity
  end

  test "the status moves forward and the assignment can be removed" do
    post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }
    assignment = Assignment.last

    patch assignment_path(assignment, assignment: { status: "confirmada" })
    assert assignment.reload.status_confirmada?

    assert_difference -> { Assignment.count }, -1 do
      delete assignment_path(assignment)
    end
    assert_equal "Quitó «Servicio comunitario» de Juan Pérez", AuditLog.asignaciones.recent.first.summary
  end

  test "whoever receives it can't remove it" do
    company = Company.create!(number: 1)
    company.memberships.create!(participant: participants(:maria))
    post participant_assignments_path(participants(:maria)), params: { assignment: { activity_id: @activity.id, status: "confirmada" } }
    assignment = Assignment.last

    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))
    get myprofile_participants_path
    assert_select "[data-assignment-id='#{assignment.id}'] button[aria-label='Eliminar asignación']", 0

    assert_no_difference -> { Assignment.count } do
      delete assignment_path(assignment)
    end
    assert_equal "Quien recibe la asignación no la puede quitar.", flash[:alert]

    post participant_assignments_path(participants(:maria)), params: { assignment: { title: "Preparar la devocional" } }
    assert_difference -> { Assignment.count }, -1, "one they gave themselves they can remove" do
      delete assignment_path(Assignment.last)
    end
  end

  test "a counselor assigns within their own company but not outside it" do
    company = Company.create!(number: 1)
    company.memberships.create!(participant: participants(:maria))
    @joven.update!(company: company)
    outsider = Participant.create!(first_name: "Ana", last_name: "Fuera", age: 15, stake: "villa_flor",
                                   shirt_number: "s", gender: "M", rol: "joven")

    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    assert_difference -> { Assignment.count }, 1 do
      post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }
    end

    assert_no_difference -> { Assignment.count } do
      post participant_assignments_path(outsider), params: { assignment: { activity_id: @activity.id } }
    end
    assert_redirected_to participant_path(outsider)
  end

  test "an auxiliar assigns to anyone below them, in any branch, but not to direction or coordination" do
    branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    company = Company.create!(number: 1, auxiliar_company: branch)
    @joven.update!(company: company)
    staff = ->(name, rol, gender) { Participant.create!(first_name: name, last_name: "Rama", age: 30, stake: "villa_flor", shirt_number: "m", gender: gender, rol: rol) }
    auxiliar = staff.("Aux", "auxiliar", "H").tap { |person| branch.memberships.create!(participant: person) }
    other_branch = AuxiliarCompany.create!(name: "Auxiliar Beta")
    other_auxiliar = staff.("Otro", "auxiliar", "H").tap { |person| other_branch.memberships.create!(participant: person) }
    other_joven = Participant.create!(first_name: "Ana", last_name: "Fuera", age: 15, stake: "villa_flor", shirt_number: "s", gender: "M",
                                      rol: "joven", company: Company.create!(number: 2, auxiliar_company: other_branch))
    below = [ @joven, other_joven, other_auxiliar, auxiliar, staff.("Asis", "consejero_asistente", "H"), staff.("Cons", "consejero", "M"),
              staff.("Logi", "logistica", "M") ]
    above = [ staff.("Dir", "director", "H"), staff.("Coord", "coordinador", "M"), staff.("DirLog", "director_logistica", "H") ]

    sign_out
    sign_in_as(User.create!(email_address: "aux@fsy.com", password: "Auxiliar1!", participant: auxiliar))

    below.each do |person|
      assert_difference -> { Assignment.count }, 1, "#{person.first_name} (#{person.rol}) está por debajo" do
        post participant_assignments_path(person), params: { assignment: { activity_id: @activity.id } }
      end
    end
    above.each do |person|
      assert_no_difference -> { Assignment.count }, "#{person.first_name} (#{person.rol}) está por encima" do
        post participant_assignments_path(person), params: { assignment: { activity_id: @activity.id } }
      end
    end
  end

  test "a consejero asistente assigns across their own branch only" do
    branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @joven.update!(company: Company.create!(number: 1, auxiliar_company: branch))
    assistant = Participant.create!(first_name: "Asis", last_name: "Rama", age: 30, stake: "villa_flor", shirt_number: "m", gender: "H", rol: "consejero_asistente")
    branch.memberships.create!(participant: assistant)
    outsider = Participant.create!(first_name: "Ana", last_name: "Fuera", age: 15, stake: "villa_flor", shirt_number: "s", gender: "M", rol: "joven")

    sign_out
    sign_in_as(User.create!(email_address: "asis@fsy.com", password: "Asistente1!", participant: assistant))

    assert_difference -> { Assignment.count }, 1 do
      post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }
    end
    assert_no_difference -> { Assignment.count } do
      post participant_assignments_path(outsider), params: { assignment: { activity_id: @activity.id } }
    end
  end

  test "a joven sees their assignments but gets no buttons" do
    post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }

    sign_out
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: @joven))

    get myprofile_participants_path
    assert_response :success
    assert_select "[data-assignments]", text: /Servicio comunitario/
    assert_select "a[href='#{new_participant_assignment_path(@joven)}']", 0

    get notifications_path
    assert_select "main [data-alert-id]", 1, "the assignment alert reaches them"
  end

  test "whoever receives it confirms it, and whoever delegated it is told" do
    company = Company.create!(number: 1)
    company.memberships.create!(participant: participants(:maria))
    @joven.update!(company: company)
    counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_out
    sign_in_as(counselor)
    post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }
    assignment = Assignment.last

    patch confirm_assignment_path(assignment)
    assert assignment.reload.status_pendiente?, "the one who delegated it doesn't confirm it"

    sign_out
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: @joven))
    get myprofile_participants_path
    assert_select "[data-assignment-id='#{assignment.id}'] [data-assignment-confirm]"

    assert_difference -> { Alert.where(recipient: participants(:maria)).count }, 1 do
      patch confirm_assignment_path(assignment)
    end
    assert assignment.reload.status_confirmada?
    assert_not_nil assignment.confirmed_at
    assert_equal "/asignaciones", Alert.recent.first.link_path
    assert_equal "Confirmó la asignación «Servicio comunitario»", AuditLog.asignaciones.recent.first.summary

    get myprofile_participants_path
    assert_select "[data-assignment-confirm]", 0
    assert_select "[data-assignment-id='#{assignment.id}'] [data-assignment-confirmed]", text: /Confirmó el/

    get assignments_path
    assert_redirected_to dashboard_path, "a joven doesn't delegate"
  end

  test "the follow-up shows one's own delegations, and full access sees every one" do
    company = Company.create!(number: 1)
    company.memberships.create!(participant: participants(:maria))
    @joven.update!(company: company)
    post participant_assignments_path(@joven), params: { assignment: { title: "Del administrador" } }
    counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_out
    sign_in_as(counselor)
    post participant_assignments_path(@joven), params: { assignment: { activity_id: @activity.id } }
    Assignment.find_by!(activity: @activity).confirm!

    get assignments_path
    assert_response :success
    assert_select "[data-assignment-row]", 1
    assert_select "[data-assignment-row]", text: /Servicio comunitario/
    assert_select "[data-assignment-row] [data-assignment-confirmed]"
    assert_select "nav a[href='#{assignments_path}']", text: /Asignaciones/

    get assignments_path(estado: "pendiente")
    assert_select "[data-assignment-row]", 0

    sign_out
    sign_in_as(users(:one))
    get assignments_path
    assert_select "[data-assignment-row]", 2
    get assignments_path(de: "mi")
    assert_select "[data-assignment-row]", 1
    assert_select "[data-assignment-row]", text: /Del administrador/
  end
end
