require "application_system_test_case"

class JovenPickerTest < ApplicationSystemTestCase
  setup do
    @link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin", requests: :ambos)
    @ana = joven("Ana", "López")
    @sofia = joven("Sofía", "Núñez", identity_document: "C999999")
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 800, deviceScaleFactor: 2, mobile: true)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "a bishop searches a joven without accents and the form asks only what that one needs" do
    visit bishop_form_path(@link.token)
    assert_no_selector "select[data-joven-select]"
    find("[data-joven-picker-open]").click

    within "dialog[open]" do
      assert_selector "li", count: 3
      find("input[type=search]").set("nunez sof")
      assert_selector "li", count: 1
      assert_selector "h3", text: /faltan \(1\)/i
      find("li button", text: "Sofía Núñez").click
    end

    assert_no_selector "dialog[open]"
    assert_selector "[data-joven-picker-open][data-chosen]", text: "Sofía Núñez"
    assert_equal @sofia.id, find("select[data-joven-select]", visible: :all).value
    assert_no_field "Número del documento"
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
  end

  test "whoever isn't on the list is typed by name, and the choice is cleared" do
    visit bishop_form_path(@link.token, joven: @ana.id)
    assert_selector "[data-joven-picker-open][data-chosen]", text: "Ana López"
    find("[data-joven-picker-open]").click
    within("dialog[open]") do
      find("input[type=search]").set("zzz")
      assert_text "Nadie con ese nombre en la lista"
      click_on "No aparece: escribir su nombre"
    end

    assert_no_selector "[data-joven-picker-open][data-chosen]"
    assert_equal "", find("select[data-joven-select]", visible: :all).value
    assert_equal "submission_typed_name", evaluate_script("document.activeElement.id")
  end

  test "a bishop confirms who comes with a tap, without losing what the form has" do
    visit bishop_form_path(@link.token, joven: @ana.id)
    fill_in "Número del documento", with: "C123456"
    within("[data-attendance-question]") { click_on "Asistirá", exact: true }
    assert_text "Guardado: Ana López asistirá."
    assert_selector "[data-unanswered-count='2']", visible: :all
    assert_selector "[data-attendance-question] button[value=confirmada][aria-pressed=true]"
    assert_field "Número del documento", with: "C123456"

    find("[data-joven-picker-open]").click
    within("dialog[open]") { find("li button", text: "Sofía Núñez").click }
    assert_selector "[data-attendance-question] button[value=confirmada][aria-pressed=false]"
    within("[data-attendance-question]") { click_on "No asistirá" }
    assert_text "no hace falta mandar nada suyo"
    assert_no_button "Enviar"
    assert_selector "[data-joven-picker-open]", text: "No asistirá"
    find("[data-next-joven]", text: "Juan Pérez").click
    assert_selector "[data-joven-picker-open]", text: "Juan Pérez"
    assert_button "Enviar"
    assert @sofia.reload.event_attendance_no_asistira?
    assert @ana.reload.event_attendance_confirmada?
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
  end

  test "on an attendance-only link the bishop answers one after another" do
    @link.update!(requests: :solo_asistencia)
    visit bishop_form_path(@link.token)
    find("[data-joven-picker-open]").click
    within("dialog[open]") do
      assert_no_button "No aparece: escribir su nombre"
      find("li button", text: "Ana López").click
    end
    within("[data-attendance-question]") { click_on "Asistirá", exact: true }
    assert_text "Guardado: Ana López asistirá."
    assert_selector "[data-answered-count]", text: "1"
    find("[data-next-joven]").click
    within("[data-attendance-question]") { click_on "No asistirá" }
    assert_selector "[data-answered-count]", text: "2"
    assert @ana.reload.event_attendance_confirmada?
  end

  test "each joven shows what was sent and what is missing, and the form asks only for the rest" do
    @link.update!(asks_permits: true)
    sent = @link.submissions.new(participant: @ana, document_type: :pasaporte, document_number: "C123456")
    sent.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    sent.save!
    visit bishop_form_path(@link.token)
    assert_no_selector "[data-part-progress]"
    find("[data-progress-details] summary").click
    within("[data-part-progress=document]") { assert_text "Ya llegó de 2 de 3 jóvenes" }
    within("[data-part-progress=authorization]") { assert_text "Faltan 3" }

    find("[data-joven-picker-open]").click
    within("dialog[open]") do
      within("li", text: "Ana López") do
        assert_selector "[data-part-state=revision]", text: "Identificación", count: 1
        assert_selector "[data-part-state=falta]", count: 3
      end
      find("li button", text: "Ana López").click
    end

    assert_selector "[data-joven-picker-open] [data-part-state=falta]", text: "Autorización"
    within("[data-attendance-question]") { click_on "Asistirá", exact: true }
    assert_selector "[data-unanswered-count='2']"
    assert_selector "[data-part-progress=document]", text: "Ya llegó de 2 de 3 jóvenes"
    assert_selector "[data-held-note]", text: "Ya enviado y en revisión: Identificación"
    assert_no_field "Número del documento"
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
    click_on "Enviar"
    assert_equal 1, DocumentSubmission.count, "without a permit there is nothing to send"

    attach_file "submission_authorization", file_fixture("tiny.png"), visible: :all
    click_on "Enviar"
    assert_text "Todavía falta su formulario."
    assert_equal 2, DocumentSubmission.pending.where(participant: @ana).count

    visit bishop_form_path(@link.token, joven: @ana.id)
    click_on "Mandarlo otra vez"
    assert_field "Número del documento"
  end

  test "the reviewer gives a typed joven their ficha with the same picker" do
    submission = @link.submissions.new(typed_name: "Anita Lopez", document_type: :pasaporte, document_number: "C123456")
    submission.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    submission.save!
    sign_in_as users(:one)
    visit document_submissions_path

    find("[data-joven-picker-open]").click
    within("dialog[open]") { find("li button", text: "Ana López").click }
    find("[data-approve-submission]").click

    assert_text "pasó a la ficha de Ana López"
    assert_equal "C123456", @ana.reload.identity_document
  end

  test "on the phone the review's two selectors go one below the other, and choosing which submissions keeps the stake" do
    submission = @link.submissions.new(participant: @ana, document_type: :pasaporte, document_number: "C123456", status: :approved,
                                         reviewed_at: Time.current, reviewed_by_name: "Admin")
    submission.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    submission.save!
    sign_in_as users(:one)
    visit document_submissions_path(stake: "bello_horizonte")

    tops = evaluate_script("[...document.querySelector('[data-document-toggles]').children].map((e) => e.getBoundingClientRect().top)")
    assert_operator tops.last, :>, tops.first
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
    click_on "Aprobados (1)"
    assert_selector "[data-reviewed-submissions=aprobados]", text: "Ana López"
    assert_current_path document_submissions_path(stake: "bello_horizonte", vista: "aprobados")
  end

  private
    def joven(first_name, last_name, **attributes)
      Participant.create!(first_name: first_name, last_name: last_name, rol: "joven", stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "s", gender: "M", age: 15, **attributes)
    end
end
