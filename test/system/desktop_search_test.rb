require "application_system_test_case"

# La barra de búsqueda del escritorio: mientras se escribe muestra jóvenes y staff. SCREENSHOTS=dir guarda capturas.
class DesktopSearchTest < ApplicationSystemTestCase
  test "typing shows jóvenes and staff, the arrows pick one and Enter opens it" do
    sign_in_as(users(:one))
    visit dashboard_path

    field = find("input[role=combobox]")
    field.fill_in(with: "ar")
    within("#desktop_search_suggestions") do
      assert_selector "[data-desktop-search-group=staff]", text: "María García"
    end
    assert_equal "true", field["aria-expanded"]
    save_screenshot(File.join(ENV["SCREENSHOTS"], "buscador-escritorio.png")) if ENV["SCREENSHOTS"]

    field.send_keys(:escape)
    assert_no_selector "#desktop_search_suggestions [data-desktop-search-results]", visible: true

    field.fill_in(with: "maria garcia")
    assert_selector "#desktop_search_suggestions a[role=option]", text: "María García"
    field.send_keys(:down)
    assert_selector "#desktop_search_suggestions a[aria-selected=true]", text: "María García"
    field.send_keys(:enter)
    assert_current_path participant_path(participants(:maria))
  end

  test "Enter without picking still goes to the jóvenes list" do
    sign_in_as(users(:one))
    visit dashboard_path

    find("input[role=combobox]").fill_in(with: "juan\n")
    assert_current_path participants_path(query: "juan")
  end
end
