require "application_system_test_case"

class SelfRegistrationFeedbackTest < ApplicationSystemTestCase
  setup do
    @link = RegistrationLink.create!(rol: :joven, expires_on: Date.current + 5, created_by_name: "Prueba")
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 800, deviceScaleFactor: 2, mobile: true)
    visit self_registration_form_path(@link.token)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "without a photo it says it was not sent, leads to the photo and then sends" do
    fill_in_answers
    click_on "Enviar mis datos"

    within("[data-send-summary]") do
      assert_text "No se envió: falta 1 dato"
      click_on "Tu foto"
    end
    assert_text "Falta tu foto: sin ella no se puede enviar."
    assert_equal 0, SelfRegistration.count

    attach_photo
    assert_no_selector "[data-send-summary]"
    assert_no_selector "[data-field-error]"
    click_on "Enviar mis datos"
    assert_sent
    assert_equal 1, SelfRegistration.count
    assert SelfRegistration.last.photo.attached?
  end

  test "an empty form lists every missing field" do
    click_on "Enviar mis datos"
    assert_text "No se envió: faltan 9 datos"
    assert_button "Nombre del contacto de emergencia"
    assert_selector "[data-field-error]", count: 9
    fill_in "Nombres", with: "Lucía"
    assert_text "No se envió: faltan 8 datos"
    fill_in "Tu correo", with: "lucia"
    click_on "Enviar mis datos"
    assert_text "No se envió: faltan 8 datos"
    assert_no_selector "#participant_email_address[aria-invalid]"
  end

  test "every required field, and only those, carries an asterisk" do
    assert_text "Los campos con * son obligatorios."
    marked = all("#formulario label, [data-photo-field] > p").select { |label| label.text.include?("*") }.map { |label| label.text.delete("*").strip }
    assert_equal [ "Tu foto", "Nombres", "Apellidos", "Género", "Fecha de nacimiento", "Talla de camisa", "Estaca o distrito", "Nombre", "Número" ], marked

    staff = RegistrationLink.create!(rol: :consejero, expires_on: Date.current + 5, created_by_name: "Prueba")
    visit self_registration_form_path(staff.token)
    fill_in "Tu correo", with: "lucia"
    click_on "Enviar mis datos"
    assert_text "Escribe un correo completo"
    assert_text "Tu teléfono *"
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
  end

  test "what the server rejects is said without losing the photo" do
    fill_in_answers
    attach_photo
    select "Cédula", from: "Documento de identidad"
    fill_in "participant_identity_document", with: "123"
    click_on "Enviar mis datos"
    within("[data-send-summary]") { assert_text "no parece una cédula" }

    fill_in "participant_identity_document", with: ""
    click_on "Enviar mis datos"
    assert_sent
    assert SelfRegistration.last.photo.attached?
  end

  test "without connection it says so and can be sent again" do
    fill_in_answers
    attach_photo
    execute_script("window.realFetch = window.fetch; window.fetch = () => new Promise((_, reject) => { window.dropConnection = () => reject(new TypeError()) })")
    click_on "Enviar mis datos"
    assert_text "Enviando… no cierres esta página"
    assert_eventually { evaluate_script("Boolean(window.dropConnection)") }
    execute_script("window.dropConnection()")
    within("[data-send-summary]") { assert_text "Revisa tu conexión" }

    execute_script("window.fetch = window.realFetch")
    click_on "Enviar mis datos"
    assert_sent
    assert_equal 1, SelfRegistration.count
  end

  test "an expired token is renewed without losing what was typed" do
    ActionController::Base.allow_forgery_protection = true
    visit self_registration_form_path(@link.token)
    fill_in_answers
    attach_photo
    execute_script("document.querySelector('#formulario input[name=authenticity_token]').value = 'vencido'")
    click_on "Enviar mis datos"
    assert_sent
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  private
    # Leer el texto mientras el navegador cambia de página da un error de ChromeDriver que Capybara no reintenta.
    def assert_sent
      assert_selector "[data-registration-done]"
      assert_text "¡Listo, Lucía!"
    end

    def attach_photo
      attach_file "self_registration_photo", file_fixture("tiny.png"), visible: :all
    end

    def fill_in_answers
      fill_in "Nombres", with: "Lucía"
      fill_in "Apellidos", with: "Pérez"
      select Participant::GENDER_LABELS.values.last, from: "Género"
      fill_in "Fecha de nacimiento", with: "14/03/2010"
      find("#participant_shirt_number option[value=m]").select_option
      find("#participant_stake option[value=bello_horizonte]").select_option
      fill_in "participant_emergency_contact_name", with: "María"
      fill_in "participant_emergency_contact_number", with: "8888 1234"
    end
end
