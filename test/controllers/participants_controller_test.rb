require "test_helper"

class ParticipantsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as(users(:one)) }

  test "index shows the first 20 jóvenes and a lazy frame for the next page" do
    create_participants(25, prefix: "Joven")

    get participants_path

    assert_response :success
    assert_match(/Mostrando 1–20 de 26/, response.body)
    assert_includes response.body, "Joven20"
    refute_includes response.body, "Joven21"
    assert_select "turbo-frame#participants_page_2[loading=lazy]" do |frames|
      assert_includes frames.first["src"], "page=2"
    end
  end

  test "next-page frame request returns the remaining jóvenes without another sentinel" do
    create_participants(25, prefix: "Joven")

    get participants_path(page: 2), headers: { "Turbo-Frame" => "participants_page_2" }

    assert_response :success
    assert_select "turbo-frame#participants_page_2"
    assert_includes response.body, "Joven21"
    assert_includes response.body, "Juan"
    refute_includes response.body, "Joven01"
    assert_select "turbo-frame#participants_page_3", count: 0
  end

  test "next-page url keeps the active filters" do
    create_participants(21, prefix: "Villa", stake: "villa_flor", ward: "los_laureles")

    get participants_path(stake: "villa_flor")

    assert_select "turbo-frame#participants_page_2" do |frames|
      assert_includes frames.first["src"], "stake=villa_flor"
      assert_includes frames.first["src"], "page=2"
    end
  end

  test "a single page renders no next-page frame" do
    get participants_path

    assert_response :success
    assert_match(/Mostrando 1–1 de 1/, response.body)
    assert_select "turbo-frame[id^='participants_page_2']", count: 0
  end

  test "filters jóvenes by company number without mixing up similar numbers" do
    participants(:juan).update!(company: Company.create!(number: 1))
    Participant.create!(first_name: "Ana", last_name: "Diez", age: 15, stake: "villa_flor", shirt_number: "s",
                        gender: "M", rol: "joven", company: Company.create!(number: 10))

    get participants_path(company: "1")

    assert_includes response.body, "Juan Pérez"
    refute_includes response.body, "Ana Diez"
  end

  test "staff list paginates staff only" do
    create_participants(21, prefix: "Staff", rol: "consejero")

    get staff_participants_path

    assert_response :success
    assert_match(/Mostrando 1–20 de 22/, response.body)
    refute_includes response.body, "Juan Pérez"
  end

  test "update saves additional notes" do
    juan = participants(:juan)

    patch participant_path(juan), params: { participant: { additional_instructions: "Usa lentes de contacto" } }

    assert_redirected_to participant_path(juan, from: nil, volver: dashboard_path)
    assert_equal "Usa lentes de contacto", juan.reload.additional_instructions
  end

  test "update saves the assigned company for the superadmin" do
    juan = participants(:juan)
    company = Company.create!(name: "Alfa 3")

    patch participant_path(juan), params: { participant: { company_id: company.id } }

    assert_equal company, juan.reload.company
  end

  test "update saves the assigned company for a director" do
    sign_out
    director = Participant.create!(first_name: "Roberto", last_name: "Sequeira", age: 45, stake: "bello_horizonte",
                                   ward: "la_rotonda", shirt_number: "l", gender: "H", rol: "director")
    sign_in_as(User.create!(email_address: "director@fsy.com", password: "Director1!", participant: director))
    juan = participants(:juan)
    company = Company.create!(name: "Beta 1")

    patch participant_path(juan), params: { participant: { company_id: company.id } }

    assert_equal company, juan.reload.company
  end

  test "the logistics area picker only shows for the logística role, and follows the role select" do
    LogisticsArea.create!(name: "Registro", checkin: true)

    get new_participant_path
    assert_select "#participant-form[data-controller~='role-fields']"
    assert_select "select[name='participant[rol]'][data-action~='role-fields#toggle']"
    assert_select "[data-logistics-area-field][hidden][data-roles='logistica'] select[disabled]"

    logistics = Participant.create!(first_name: "Lu", last_name: "Gística", age: 30, stake: "villa_flor", shirt_number: "m",
                                    gender: "M", rol: :logistica)
    get edit_participant_path(logistics)
    assert_select "[data-logistics-area-field]:not([hidden]) select:not([disabled])"
  end

  test "leaving logística drops the area" do
    area = LogisticsArea.create!(name: "Finanzas", finance: true)
    logistics = Participant.create!(first_name: "Lu", last_name: "Gística", age: 30, stake: "villa_flor", shirt_number: "m",
                                    gender: "M", rol: :logistica, logistics_area: area)

    logistics.update!(rol: :auxiliar)

    assert_nil logistics.reload.logistics_area_id
  end

  test "edit renders every section of the redesigned form" do
    get edit_participant_path(participants(:juan))

    assert_response :success
    assert_select "form#participant-form"
    [ "Esencial", "Información general", "Contacto", "Médico", "Notas" ].each do |title|
      assert_select "h2", text: title
    end
    assert_select "button[type=submit][form='participant-form']", text: /Actualizar/
    assert_select "input[type=file][name='participant[avatar]'][data-avatar-preview-target=input]"
  end

  test "edit has a section index and a save bar that stays at hand, and no assignments block" do
    juan = participants(:juan)
    juan.assignments.create!(title: "Primera oración", assigned_by_name: "Marta Jiménez")

    get edit_participant_path(juan)

    assert_equal %w[ficha-esencial ficha-general ficha-contacto ficha-medico ficha-notas],
                 css_select("[data-form-index] a").map { |link| link["href"].delete_prefix("#") }
    %w[ficha-esencial ficha-general ficha-contacto ficha-medico ficha-notas].each { |id| assert_select "section##{id}" }
    assert_select "[data-form-save-bar].sticky button[type=submit][form='participant-form']", text: /Actualizar/
    assert_select "form#participant-form input[name^='assignment']", 0
    assert_not_includes response.body, "Las asignaciones se agregan desde el perfil"
  end

  test "edit offers delete to admins, and the password change only on one's own ficha" do
    juan = participants(:juan)

    get edit_participant_path(juan, from: "myprofile")
    assert_select "button", text: /Borrar participante/
    assert_select "a[href='#{edit_password_change_path}']", count: 0, message: "someone else's ficha, even with from=myprofile"

    maria = participants(:maria)
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: maria))
    get edit_participant_path(maria, from: "myprofile")
    assert_select "a[href='#{edit_password_change_path}']"
  end

  test "cancel and back links ignore unsafe volver values" do
    juan = participants(:juan)

    [ "javascript:alert(1)", "//evil.example", "/\\evil.example" ].each do |unsafe|
      get edit_participant_path(juan, volver: unsafe)
      assert_select "a", text: "Cancelar" do |links|
        assert_equal participant_path(juan), links.first["href"], "#{unsafe} should fall back to the ficha being edited"
      end
    end

    get edit_participant_path(juan, volver: "/participants?page=2")
    assert_select "a", text: "Cancelar" do |links|
      assert_equal "/participants?page=2", links.first["href"]
    end
  end

  test "new renders the create action without destructive options" do
    get new_participant_path

    assert_response :success
    assert_select "button[form='participant-form']", text: /Crear/
    assert_select "button", text: /Borrar participante/, count: 0
  end

  test "profile shows assignment data under Información general and an honest empty Asignaciones state" do
    juan = participants(:juan)
    company = Company.create!(name: "Alfa 3")
    participants(:maria).update!(company: company) # su consejera, por el personal de la compañía
    juan.update!(company: company, room: "204", m_person_in_charge: "Ana Ruiz", h_person_in_charge: "Pedro González")

    get participant_path(juan)

    assert_response :success
    assert_select "h2", text: "Información general"
    assert_select "a[href^='#{company_path(company)}?volver=']", text: "Alfa 3"
    assert_select "a[href^='#{participant_path(participants(:maria))}?volver=']", text: "María García"
    refute_includes response.body, "Ana Ruiz", "the counselors come from the company's staff, not what was copied on the ficha"
    assert_select "[data-empty-state='asignaciones']", text: /Sin asignaciones todavía/
    refute_includes response.body, "Primera oración"
  end

  test "Mi perfil shows the signed-in participant, their QR and the way back home" do
    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get myprofile_participants_path

    assert_response :success
    assert_select "h1", text: "María García"
    assert_select "[data-page-back] a[href='#{dashboard_path}']", text: /Inicio/
    assert_select "[data-profile-qr]", text: /Código QR/
    assert_select "a[href*='from=myprofile']", text: /Editar/
  end

  test "Mi perfil explains when the account has no linked participant" do
    get myprofile_participants_path

    assert_response :success
    assert_includes response.body, "no tiene un perfil de participante"
  end

  test "the kitchen filter narrows the list and says so" do
    participants(:juan).update!(medical_information: "Alérgico al maní")
    Participant.create!(first_name: "Sin", last_name: "Alergias", age: 15, stake: "las_americas",
                        shirt_number: "m", gender: "M", rol: :joven, medical_information: "Ninguna")

    get participants_path(care: "medical_information")

    assert_response :success
    assert_select "[data-active-filters] [data-active-filter='care']", text: /Con información médica/
    assert_select "tbody tr", 1
    assert_includes response.body, "Juan"
    refute_includes response.body, "Sin Alergias"
  end

  test "only full access filters by emotional information" do
    participants(:juan).update!(emotional_information: "Ansiedad; a veces necesita un momento a solas.")

    get participants_path(care: "emotional_information")
    assert_select "select[name=care] option[value=emotional_information]", text: "Con información emocional"
    assert_select "[data-active-filter='care']", text: /Con información emocional/
    assert_select "tbody tr", 1

    coordinator = Participant.create!(first_name: "Coor", last_name: "Dinador", age: 40, stake: "villa_flor", shirt_number: "l",
                                      gender: "H", rol: :coordinador)
    sign_in_as(User.create!(email_address: "coor@fsy.com", password: "Coordina1!", participant: coordinator))
    get participants_path(care: "emotional_information")
    assert_select "select[name=care] option[value=emotional_information]"

    counselor = Participant.create!(first_name: "Con", last_name: "Sejero", age: 25, stake: "villa_flor", shirt_number: "m",
                                    gender: "H", rol: :consejero)
    sign_in_as(User.create!(email_address: "consejero@fsy.com", password: "Consejo1!", participant: counselor))
    get participants_path(care: "emotional_information")
    assert_select "select[name=care] option[value=emotional_information]", 0
    assert_select "[data-active-filter='care']", 0, "the filter is ignored, not applied in secret"
    assert_select "tbody tr", Participant.joven.count
  end

  test "each active filter can be dropped on its own, keeping the rest" do
    get participants_path(care: "medical_information", gender: "M", query: "jua")

    assert_select "[data-active-filter='care'][href*='gender=M']"
    assert_select "[data-active-filter='care'][href*='care=']", 0, "el enlace quita justo ese filtro"
    assert_select "[data-active-filter='gender'][href*='care=medical_information']"
  end

  test "with no filters there is no filter bar to clear" do
    get participants_path

    assert_select "[data-active-filters]", 0
  end

  test "searching shows the count but no chip: the text is already in the box" do
    get participants_path(query: "jua")

    assert_select "[data-active-filters]", 1
    assert_select "[data-active-filter='query']", 0
    assert_select "[data-active-filters]", text: /resultado/
  end

  test "the filter bar works on the staff list too, and lives inside the table frame" do
    get staff_participants_path(rol: "consejero", stake: "las_americas")

    assert_response :success
    assert_select "turbo-frame#participants_table [data-active-filters]", 1, "debe redibujarse al filtrar"
    assert_select "[data-active-filter='rol']", text: /Consejero/
    assert_select "[data-active-filter='stake'][href*='rol=consejero']"
    assert_select "a[data-clear-filters][href='#{staff_participants_path}']"
  end

  test "removing a filter navigates the whole page, so the dropdowns follow" do
    get participants_path(gender: "M")

    assert_select "[data-active-filter='gender'][data-turbo-frame='_top']", 1
    assert_select "a[data-clear-filters][data-turbo-frame='_top']", 1
  end

  test "the way back ignores unsafe volver values" do
    get participant_path(participants(:juan), volver: "javascript:alert(1)")

    assert_select "[data-page-back] a", text: /Jóvenes/ do |links|
      assert_equal participants_path, links.first["href"]
    end
  end

  test "the profile carries a QR that opens the very same ficha" do
    juan = participants(:juan)

    get participant_path(juan)

    assert_select "[data-profile-qr]", 1
    assert_select "dialog[data-dialog-name='qr'] [role='img'] > svg", 1
    assert_select "dialog[data-dialog-name='qr']", html: /#{Regexp.escape(juan.full_name)}/
  end

  test "update records the edited fields in the history" do
    juan = participants(:juan)
    company = Company.create!(name: "Alfa 3")

    patch participant_path(juan), params: { participant: { room: "204", company_id: company.id } }

    log = AuditLog.recent.first
    assert log.participantes?
    assert_equal "Actualizó cuarto y compañía de Juan Pérez", log.summary
  end

  test "update without changes does not add history noise" do
    juan = participants(:juan)

    assert_no_difference -> { AuditLog.count } do
      patch participant_path(juan), params: { participant: { room: juan.room } }
    end
  end

  test "saving the form untouched adds no history, even though it sends every field blank" do
    juan = participants(:juan)
    juan.update!(contact_info: { "phone_number" => "8888 1111" }, medical_info: { "diet" => "Sin gluten" })
    untouched = { phone_number: "8888 1111", email_address: "", emergency_contact_number: "", emergency_contact_name: "",
                  emergency_contact_relation: "", medical_information: "", diet: "Sin gluten", additional_medical_notes: "",
                  additional_instructions: "" }

    assert_no_difference -> { AuditLog.count } do
      patch participant_path(juan), params: { participant: untouched }
    end
  end

  test "an edit inside contact or medical info names what changed" do
    juan = participants(:juan)

    patch participant_path(juan), params: { participant: { phone_number: "8888 2222", medical_information: "Alérgico al maní", email_address: "" } }

    assert_equal "Actualizó teléfono y información médica de Juan Pérez", AuditLog.recent.first.summary
  end

  test "destroy records the deleted participant by name" do
    juan = participants(:juan)

    delete participant_path(juan)

    assert_equal "Eliminó el registro de Juan Pérez", AuditLog.recent.first.summary
  end

  private

  def create_participants(count, prefix:, **attrs)
    count.times do |i|
      Participant.create!({
        first_name: format("%s%02d", prefix, i + 1), last_name: "Prueba", age: 16,
        stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", gender: "M", rol: "joven"
      }.merge(attrs))
    end
  end

  test "a ficha without second contact or bishop says so in one line instead of rows of dashes" do
    sign_in_as(users(:one))
    joven = participants(:juan)
    joven.update!(emergency_contact_name: "Ana Pérez", emergency_contact_number: "8888 0000")

    get participant_path(joven)

    assert_select "[data-emergency-contact='1'] [data-emergency-empty]", 0
    assert_select "[data-emergency-contact='2'] [data-emergency-empty]", text: "Sin registrar."
    assert_select "[data-bishop-empty]", text: "Sin registrar."
  end
end
