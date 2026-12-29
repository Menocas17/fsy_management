require "test_helper"

class SelfRegistrationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @link = RegistrationLink.create!(rol: :joven, expires_on: Date.current + 5, created_by_name: "Prueba")
  end

  def answers(**extra)
    { first_name: "Lucía", last_name: "Pérez", gender: "M", birth_date: "14/03/2010", shirt_number: "m",
      stake: "bello_horizonte", ward: "la_rotonda", emergency_contact_name: "María", emergency_contact_number: "8888 1234",
      medical_information: "Alergia al maní" }.merge(extra)
  end

  def photo
    fixture_file_upload("tiny.png", "image/png")
  end

  def staff(rol, area: nil)
    person = Participant.create!(first_name: "Persona", last_name: rol.to_s.titleize, age: 30, stake: "bello_horizonte",
                                 shirt_number: "m", gender: "H", rol: rol, logistics_area: area)
    sign_in_as(User.create!(email_address: "#{person.id}@fsy.com", password: "Password1!", participant: person))
  end

  test "anyone with the link sends their data, without signing in, and nothing touches the fichas" do
    get self_registration_form_path(@link.token)
    assert_response :success

    assert_no_difference -> { Participant.count } do
      assert_difference -> { SelfRegistration.pending.count }, 1 do
        post self_registration_form_path(@link.token), params: { participant: answers(rol: "director", company_id: "x"), self_registration: { photo: photo } }
      end
    end
    assert_redirected_to self_registration_form_done_path(@link.token, nombre: "Lucía")
    registration = SelfRegistration.last
    assert_equal "2010-03-14", registration.answers["birth_date"]
    assert_not registration.answers.key?("rol")
    assert_not registration.answers.key?("company_id")
    assert registration.photo.attached?
  end

  test "what is missing is said, and the photo is required" do
    post self_registration_form_path(@link.token), params: { participant: answers(emergency_contact_name: "", birth_date: "") }
    assert_response :unprocessable_entity
    assert_select "[data-registration-errors]", text: /contacto de emergencia/
    assert_select "[data-registration-errors]", text: /foto/i
    assert_equal 0, SelfRegistration.count
  end

  test "staff must give phone and email; a revoked link no longer opens" do
    staff_link = RegistrationLink.create!(rol: :consejero, expires_on: Date.current + 5, created_by_name: "Prueba")
    post self_registration_form_path(staff_link.token), params: { participant: answers(birth_date: "01/01/1995"), self_registration: { photo: photo } }
    assert_select "[data-registration-errors]", text: /teléfono/

    staff_link.revoke!
    get self_registration_form_path(staff_link.token)
    assert_response :not_found
  end

  test "full access approves: the ficha gets the role of the link, the corrections and the photo" do
    post self_registration_form_path(@link.token), params: { participant: answers, self_registration: { photo: photo } }
    registration = SelfRegistration.last
    company = Company.create!(number: 7)
    sign_in_as(users(:one))

    get self_registration_path(registration)
    assert_response :success
    assert_select "input[name='participant[first_name]'][value='Lucía']"
    assert_select "[data-form-index] a", 4
    assert_select "[data-reject-open]", 1
    assert_select "[data-form-save-bar].sticky button[type=submit][form='participant-form']", text: /Aprobar/
    assert_select "[data-form-save-bar] [data-reject-open]"

    assert_difference -> { Participant.joven.count }, 1 do
      patch approve_self_registration_path(registration), params: { participant: answers(first_name: "Lucía Andrea", rol: "joven", company_id: company.id) }
    end
    participant = registration.reload.participant
    assert registration.approved?
    assert_equal "Lucía Andrea", participant.first_name
    assert_equal company, participant.company
    assert_equal registration.photo.blob, participant.avatar.blob
    assert_redirected_to participant_path(participant)

    patch approve_self_registration_path(registration), params: { participant: answers }
    assert_redirected_to self_registrations_path
    assert_equal 1, Participant.where(first_name: "Lucía Andrea").count
  end

  test "a possible duplicate is flagged, and it can be discarded" do
    post self_registration_form_path(@link.token), params: { participant: answers(first_name: "Juan", last_name: "Pérez", gender: "H"), self_registration: { photo: photo } }
    registration = SelfRegistration.last
    participants(:juan).update_columns(birth_date: Date.new(2010, 3, 14))
    sign_in_as(users(:one))

    get self_registration_path(registration)
    assert_select "[data-possible-match]", text: /Juan Pérez/

    participants(:juan).reserve!
    get self_registration_path(registration)
    assert_select "[data-possible-match] a[href='#{reserves_path(rol: "joven")}']", text: /Juan Pérez/

    assert_select "[data-reject-dialog] input[name=motivo][value='Ya tenía ficha']"
    patch reject_self_registration_path(registration), params: { motivo: "Ya tenía ficha", motivo_otro: "" }
    assert registration.reload.rejected?
    assert_equal "Ya tenía ficha", registration.rejection_reason
  end

  test "director de logística creates only logística links and does not review" do
    area = LogisticsArea.create!(name: "Cocina")
    staff(:director_logistica)

    post registration_links_path, params: { registration_link: { rol: "consejero", expires_on: Date.current + 3 } }
    assert_equal 1, RegistrationLink.count

    post registration_links_path, params: { registration_link: { rol: "logistica", logistics_area_id: area.id, expires_on: Date.current + 3 } }
    assert_equal area, RegistrationLink.recent.first.logistics_area

    get self_registrations_path
    assert_redirected_to dashboard_path
    staff(:consejero)
    get registration_links_path
    assert_redirected_to dashboard_path
  end

  test "the public forms open on an iPhone with Safari 16, the rest of the app asks for a newer one" do
    safari16 = { "HTTP_USER_AGENT" => "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1" }
    get self_registration_form_path(@link.token), headers: safari16
    assert_response :success
    get bishop_form_path(BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 3, created_by_name: "Prueba").token), headers: safari16
    assert_response :success
    get new_session_path, headers: safari16
    assert_response :not_acceptable
  end

  test "the document number has to look like the chosen document" do
    attempt = ->(**extra) do
      post self_registration_form_path(@link.token), params: { participant: answers(**extra), self_registration: { photo: photo } }
    end

    assert_no_difference -> { SelfRegistration.count } do
      attempt.(identity_document: "hola mundo")
      assert_select "[data-registration-errors]", text: /Elige qué documento es/
      attempt.(document_type: "cedula", identity_document: "cualquier cosa")
      assert_select "[data-registration-errors]", text: /no parece una cédula/
      attempt.(document_type: "cedula", identity_document: "001-310299-1000A")
      assert_select "[data-registration-errors]", text: /no es una fecha/
      attempt.(document_type: "cedula", identity_document: "001-150310-1000A")
      assert_select "[data-registration-errors]", text: %r{la cédula dice 15/03/2010}
      attempt.(document_type: "pasaporte", identity_document: "ABCDEF")
      assert_select "[data-registration-errors]", text: /no parece un pasaporte/
      attempt.(document_type: "partida", identity_document: "no sé")
      assert_select "[data-registration-errors]", text: /partida de nacimiento/
    end

    attempt.(document_type: "cedula", identity_document: "001-140310-1000a")
    assert_equal({ "document_type" => "cedula", "identity_document" => "0011403101000A" },
                 SelfRegistration.last.answers.slice("document_type", "identity_document"))
    attempt.(document_type: "partida", identity_document: "Partida 123, tomo 45, folio 67")
    assert_equal "Partida 123, tomo 45, folio 67", SelfRegistration.last.answers["identity_document"]

    staff_link = RegistrationLink.create!(rol: :consejero, expires_on: Date.current + 5, created_by_name: "Prueba")
    get self_registration_form_path(staff_link.token)
    assert_select "select#participant_document_type option[value=partida]", 0
  end

  test "registro opens Documentos and reviews every self-registration, staff ones too" do
    staff_link = RegistrationLink.create!(rol: :consejero, expires_on: Date.current + 5, created_by_name: "Prueba")
    post self_registration_form_path(staff_link.token),
         params: { participant: answers(birth_date: "01/01/1995", phone_number: "8888 0000", email_address: "ana@example.com"), self_registration: { photo: photo } }
    registration = SelfRegistration.last
    staff(:auxiliar)
    User.order(:created_at).last.update!(checkin_access_granted: true)

    get document_submissions_path
    assert_response :success
    get bishop_links_path
    assert_response :success
    get self_registrations_path
    assert_select "a[href='#{self_registration_path(registration)}']"
    get self_registration_path(registration)
    assert_response :success

    assert_difference -> { Participant.consejero.count }, 1 do
      patch approve_self_registration_path(registration),
            params: { participant: answers(rol: "consejero", birth_date: "01/01/1995", phone_number: "8888 0000", email_address: "ana@example.com") }
    end
    assert registration.reload.approved?
  end

  test "the list filters by the stake and ward the person wrote" do
    post self_registration_form_path(@link.token), params: { participant: answers, self_registration: { photo: photo } }
    post self_registration_form_path(@link.token), params: { participant: answers(first_name: "Marta", stake: "villa_flor", ward: "los_laureles"), self_registration: { photo: photo } }
    sign_in_as(users(:one))

    get self_registrations_path(stake: "villa_flor", ward: "los_laureles")
    assert_select "[data-self-registrations] li", 1
    assert_select "[data-self-registrations]", text: /Marta/

    get self_registrations_path(stake: "bello_horizonte")
    assert_select "[data-self-registrations] li", 1
    assert_select "[data-self-registrations]", text: /Lucía/
  end

  test "the joven link prints a QR poster" do
    sign_in_as(users(:one))
    get registration_links_path
    assert_select "[data-poster-link='#{@link.id}']"
    get poster_registration_link_path(@link)
    assert_equal "application/pdf", response.media_type
  end
end
