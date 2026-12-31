require "application_system_test_case"

class PhotoSourceTest < ApplicationSystemTestCase
  setup do
    emulate_phone(width: 320, height: 800)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    stop_emulating_phone
  end

  test "the self-registration opens the camera or the gallery, whichever button is tapped" do
    link = RegistrationLink.create!(rol: :joven, expires_on: Date.current + 5, created_by_name: "Prueba")
    visit self_registration_form_path(link.token)
    assert_no_text "Tomar o elegir foto"

    assert_equal({ "capture" => "user", "accept" => "image/*" }, opened_by { click_on "Tomar foto" })
    assert_equal({ "capture" => nil, "accept" => "image/*" }, opened_by { find("[data-photo-source] label").click })
  end

  test "the bishop's signed permits ask the camera only for images and the gallery for PDFs too" do
    link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin", requests: :ambos, asks_permits: true)
    visit bishop_form_path(link.token)

    within first("[data-permits-part] [data-photo-field]") do
      assert_equal({ "capture" => "environment", "accept" => "image/*" }, opened_by { click_on "Tomar foto" })
      assert_equal({ "capture" => nil, "accept" => "image/*,application/pdf" }, opened_by { find("label", text: "Elegir archivo").click })
    end
  end

  test "the ficha's photo and document offer both buttons" do
    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    sign_in_as(users(:one))
    visit edit_participant_path(participants(:juan))
    assert_equal "environment", opened_by { click_on "Tomar foto" }["capture"]

    visit participant_path(participants(:juan))
    within("[data-identity-photo]") { assert_equal "environment", opened_by { click_on "Tomar foto" }["capture"] }
  end

  private
    def opened_by
      execute_script(<<~JS)
        window.opened = null;
        document.addEventListener('click', (event) => {
          if (event.target.type !== 'file') return;
          event.preventDefault();
          window.opened = { capture: event.target.getAttribute('capture'), accept: event.target.accept };
        });
      JS
      yield
      assert_eventually { evaluate_script("window.opened") }
      assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
      evaluate_script("window.opened")
    end
end
