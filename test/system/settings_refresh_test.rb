require "application_system_test_case"

class SettingsRefreshTest < ApplicationSystemTestCase
  test "creating the TV link keeps the page where it was and shows the notice" do
    sign_in_as(users(:one))
    visit settings_path

    section = find("#settings-tv")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", section)
    before = scroll_top
    assert_operator before, :>, 300

    within("#settings-tv") { click_on "Crear enlace" }
    assert_text "Enlace de la pantalla listo."
    within("#settings-tv") { assert_button "Cambiar enlace" }
    assert_in_delta before, scroll_top, 40
  end

  test "switching a registro in the opening plan keeps the page where it was" do
    sign_in_as(users(:one))
    visit settings_path

    section = find("#settings-opening")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", section)
    before = scroll_top

    within("#settings-opening") { first("button[role=switch][aria-checked=false]").click }
    within("dialog[data-confirm-target='modal'][open]") { find("button[value=confirm]").click } if has_selector?("dialog[data-confirm-target='modal'][open]", wait: 1)
    within("#settings-opening") { assert_selector "button[role=switch][aria-checked=true]" }
    assert_in_delta before, scroll_top, 40
  end

  private
    def scroll_top
      page.evaluate_script("Math.max(window.scrollY, document.querySelector('main')?.scrollTop || 0, document.scrollingElement.scrollTop)")
    end
end
