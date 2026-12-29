require "application_system_test_case"

class SelectSheetTest < ApplicationSystemTestCase
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "on a computer a filter opens its list under the field, searches without accents and filters the table" do
    sign_in_as users(:one)
    visit participants_path
    field = find_field("Filtrar por barrio o rama")
    field.click

    within "dialog[open]" do
      assert_equal "Buscar en la lista", evaluate_script("document.activeElement.labels[0].textContent.trim()")
      assert_selector "li button[aria-current=true]", text: "Cualquiera"
      find("input[type=search]").set("rotonda")
      assert_selector "li button", count: 1
      find("input[type=search]").send_keys(:enter)
    end

    assert_no_selector "dialog[open]"
    assert_current_path(/ward=la_rotonda/)
    assert_equal "la_rotonda", find_field("Filtrar por barrio o rama").value
  end

  test "the list opens beside its field and the keyboard picks from it" do
    sign_in_as users(:one)
    visit participants_path
    field = find_field("Filtrar por género")
    field.send_keys(:arrow_down)
    wait_until_still "dialog[open]"
    boxes = evaluate_script("['dialog[open]', '[aria-label=\"Filtrar por género\"]'].map((s) => document.querySelector(s).getBoundingClientRect().toJSON())")
    assert_operator boxes.first["top"], :>=, boxes.last["bottom"]
    assert_in_delta boxes.first["left"], boxes.last["left"], 2

    find("dialog[open] li button[aria-current=true]").send_keys(:arrow_down)
    page.driver.browser.switch_to.active_element.send_keys(:enter)
    assert_current_path(/gender=[MH]/)
  end

  test "escape closes only the list, not the filters under it" do
    sign_in_as users(:one)
    on_phone
    visit participants_path
    find("[data-filter-sheet-trigger]").click
    assert_selector "#participant-filters[data-open]"
    wait_until_still "#participant-filters"
    tap find_field("Filtrar por género")
    assert_selector "dialog[open]:not([data-sheet]) li button", text: "Mujer"
    find("dialog[open] li button", match: :first).send_keys(:escape)

    assert_no_selector "dialog[open]"
    assert_selector "#participant-filters[data-open]"
  end

  test "inside the filters a long list opens centered instead of a second sheet, and a short one stays by its field" do
    sign_in_as users(:one)
    on_phone
    visit participants_path
    find("[data-filter-sheet-trigger]").click
    wait_until_still "#participant-filters"
    tap find_field("Filtrar por barrio o rama")
    wait_until_still "dialog[open]"
    above, below = evaluate_script("(({ top, bottom }) => [top, innerHeight - bottom])(document.querySelector('dialog[open]').getBoundingClientRect())")
    assert_operator below, :>, 16
    assert_in_delta above, below, 2
    within "dialog[open][data-nested]" do
      assert_selector "h2", text: "Barrio / Rama"
      find("input[type=search]").set("rotonda")
      assert_selector "h3", text: /\(1\)/
      find("button[aria-label=Cerrar]").click
    end
    assert_no_selector "dialog[open]"

    tap find_field("Filtrar por género")
    wait_until_still "dialog[open]"
    assert_no_selector "dialog[open] h2"
    list, field = evaluate_script("['dialog[open]', '[aria-label=\"Filtrar por género\"]'].map((s) => document.querySelector(s).getBoundingClientRect().toJSON())")
    assert_in_delta field["left"], list["left"], 2
    assert_operator [ (list["top"] - field["bottom"]).abs, (field["top"] - list["bottom"]).abs ].min, :<, 10
  end

  test "on the phone a tap opens the list in the public form and the change reaches the form" do
    link = RegistrationLink.create!(rol: :joven, expires_on: Date.current + 10, created_by_name: "Admin")
    on_phone
    visit self_registration_form_path(link.token)
    tap find_field("participant[stake]")
    within "dialog[open]" do
      assert_no_selector "li[data-blank]"
      find("li button", text: "Bello Horizonte").click
    end

    assert_no_selector "dialog[open]"
    assert_equal "bello_horizonte", find_field("participant[stake]").value
    tap find_field("participant[ward]")
    assert_selector "dialog[open]:not([data-nested]) li button", text: Participant.ward_label("la_rotonda")
    assert_equal evaluate_script("document.documentElement.clientWidth"), evaluate_script("document.documentElement.scrollWidth")
  end

  private
    def on_phone
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 800, deviceScaleFactor: 2, mobile: true)
    end

    def wait_until_still(selector)
      assert_eventually { evaluate_script("document.querySelector(arguments[0]).getAnimations().length === 0", selector) }
    end

    def tap(field)
      field.scroll_to(field, align: :center)
      x, y = field.evaluate_script("(({ left, top, width, height }) => [left + width / 2, top + height / 2])(this.getBoundingClientRect())")
      page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x: x, y: y } ])
      page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    end
end
