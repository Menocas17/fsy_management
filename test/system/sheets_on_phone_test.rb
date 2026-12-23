require "application_system_test_case"

class SheetsOnPhoneTest < ApplicationSystemTestCase
  setup do
    @admin = users(:one)
    @admin.update!(simple_mode: true)
  end

  teardown do
    cdp("Emulation.clearDeviceMetricsOverride")
    cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "the Más sheet closes when dragged down, and comes back closed after leaving through it" do
    sign_in_as(@admin)
    emulate_phone(390)
    visit agenda_path

    open_more
    sheet = find("dialog[data-dialog-name='mas'] [data-controller='sheet-drag']")
    drag(from: sheet.rect.y + 20, by: 260)
    assert_no_selector "dialog[data-dialog-name='mas'][open]", visible: :all

    open_more
    drag(from: sheet.rect.y + 20, by: 30, steps: 30)
    assert_selector "dialog[data-dialog-name='mas'][open]"

    within("[data-more-items]") { click_on "Alertas" }
    assert_current_path alerts_path
    go_back
    assert_current_path agenda_path
    assert_no_selector "dialog[open]", visible: :all
  end

  test "the Más sheet says there is more below until the list reaches its end" do
    sign_in_as(@admin)
    emulate_phone(390, height: 700)
    visit agenda_path

    open_more
    hint = find("[data-more-scroll-hint]")
    page.save_screenshot(File.join(ENV["MAS_SHOTS"], "mas-con-aviso.png")) if ENV["MAS_SHOTS"]
    hint.click_on "Desliza para ver más"
    page.execute_script("const list = document.querySelector('[data-more-items]'); list.scrollTop = list.scrollHeight")
    assert_no_selector "[data-more-scroll-hint]"
    page.save_screenshot(File.join(ENV["MAS_SHOTS"], "mas-al-final.png")) if ENV["MAS_SHOTS"]
  end

  test "the filter sheet closes when dragged down" do
    sign_in_as(@admin)
    emulate_phone(390)
    visit staff_participants_path

    find("[data-filter-sheet-trigger]").click
    sheet = find("[data-filter-sheet-target='sheet'][data-open]")
    sleep 0.4
    drag(from: sheet.rect.y + 12, by: 300)
    assert_no_selector "[data-filter-sheet-target='sheet'][data-open]", visible: :all
    assert_equal "false", find("[data-filter-sheet-trigger]")["aria-expanded"]
  end

  test "on a 320 px phone the trainings actions share one row" do
    ScanWindow.activate!(ScanWindow.for(Training.create!(name: "Primera", held_on: Date.current)))
    sign_in_as(@admin)
    emulate_phone(320)
    visit agenda_trainings_path

    within("[data-training-actions]") do
      new_training = find_link("Nueva capacitación")
      assert_equal "Nueva", new_training.text
      assert_no_link "PDF de asistencia"
    end
    rects = all("[data-training-actions] > a").map(&:rect)
    assert_equal 2, rects.size, "escanear y crear"
    assert_equal 1, rects.map(&:y).uniq.size, "los botones van en una sola fila"
    assert_equal evaluate_script("window.innerWidth"), evaluate_script("document.documentElement.scrollWidth")
  end

  test "opening Más on the trainings page does not shift the app" do
    Training.create!(name: "Primera", held_on: Date.current - 7.days)
    Training.create!(name: "Segunda", held_on: Date.current + 7.days)
    12.times do |i|
      participants(:juan).dup.tap { |staff| staff.assign_attributes(last_name: "Número #{i}", rol: "logistica", company: nil, room: nil) }.save!(validate: false)
    end
    sign_in_as(@admin)
    emulate_phone(390)
    visit agenda_trainings_path
    assert_selector "[data-staff-row]", minimum: 12

    assert_equal [ 390, 844 ], evaluate_script("[document.documentElement.scrollWidth, document.documentElement.scrollHeight]")
    open_more
    assert_equal [ 0, 0 ], evaluate_script("[document.scrollingElement.scrollLeft, document.scrollingElement.scrollTop]")
    assert_equal 390, evaluate_script("window.innerWidth")
    assert_in_delta 844, evaluate_script("document.querySelector(\"dialog[data-dialog-name='mas']\").getBoundingClientRect().bottom"), 1
  end

  private
    def emulate_phone(width, height: 844)
      cdp("Emulation.setDeviceMetricsOverride", width: width, height: height, deviceScaleFactor: 2, mobile: true)
      cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    end

    def open_more
      find("[data-bottom-nav-item='Más']").click
      assert_selector "dialog[data-dialog-name='mas'][open]"
      sleep 0.2
    end

    def drag(from:, by:, steps: 10, x: 195)
      cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x: x, y: from } ])
      (1..steps).each do |step|
        cdp("Input.dispatchTouchEvent", type: "touchMove", touchPoints: [ { x: x, y: from + by * step / steps } ])
      end
      cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    end

    def cdp(command, **params)
      page.driver.browser.execute_cdp(command, **params)
    end
end
