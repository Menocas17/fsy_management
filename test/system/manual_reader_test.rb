require "application_system_test_case"

class ManualReaderTest < ApplicationSystemTestCase
  setup do
    pdf = Prawn::Document.new
    3.times do |index|
      pdf.start_new_page unless index.zero?
      pdf.text "Hoja de prueba #{index + 1}", size: 24
    end
    Manual.for(:lideres).tap do |manual|
      manual.file.attach(io: StringIO.new(pdf.render), filename: "manual-lideres.pdf", content_type: "application/pdf")
      manual.save!
    end
  end

  test "the leaders' manual opens inside the app, turns pages and remembers where one was" do
    sign_in_as(users(:one))
    visit manuals_path
    find("[data-manual-link='lideres']").click

    assert_selector "[data-manual-reader='lideres'] [data-page='1'] canvas"
    assert_selector "[data-pdf-reader-target='total']", text: "3"

    find("[data-pdf-reader-target='next']", match: :first, visible: true).click
    assert_selector "[data-pdf-reader-target='current']", text: "2"
    assert_selector "[data-page='2'] canvas"

    visit manuals_path
    assert_selector "[data-manual-link='lideres'] [data-manual-progress-target='action']", text: "Seguir leyendo"
    find("[data-manual-link='lideres']").click
    assert_selector "[data-pdf-reader-target='current']", text: "2"
  end

  test "typing a page number jumps there, and the search highlights every match like Ctrl+F" do
    sign_in_as(users(:one))
    visit read_manual_path(:lideres)
    assert_selector "[data-page='1'] canvas"

    find("#manual-page").fill_in(with: "3\n")
    assert_selector "[data-pdf-reader-target='current']", text: "3"

    find("body").send_keys([ :control, "f" ])
    find("[data-pdf-reader-target='searchInput']").fill_in(with: "hoja de PRUEBA")
    assert_selector "[data-pdf-reader-target='searchCount']", text: "3/3"
    assert_selector "[data-page='3'] [data-current-match]"

    find("[data-pdf-reader-target='searchInput']").send_keys(:enter)
    assert_selector "[data-pdf-reader-target='searchCount']", text: "1/3"
    assert_selector "[data-page='1'] [data-current-match]"
    assert_selector "[data-pdf-reader-target='current']", text: "1"

    find("[data-pdf-reader-target='searchInput']").fill_in(with: "inexistente")
    assert_selector "[data-pdf-reader-target='searchCount']", text: "Sin resultados"
    assert_no_selector "[data-highlights]"
  end

  test "on a phone, dragging down inside the reader scrolls the manual back up instead of reloading the page" do
    sign_in_as(users(:one))
    cdp("Emulation.setDeviceMetricsOverride", width: 412, height: 892, deviceScaleFactor: 2, mobile: true)
    cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    visit read_manual_path(:lideres)
    assert_selector "[data-page='1'] canvas"

    page.execute_script("document.querySelector('[data-pdf-reader-target=viewport]').scrollTop = 900")
    page.execute_script("document.body.dataset.beforeReload = '1'")
    before = page.evaluate_script("document.querySelector('[data-pdf-reader-target=viewport]').scrollTop")

    cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x: 200, y: 300 } ])
    (1..12).each { |step| cdp("Input.dispatchTouchEvent", type: "touchMove", touchPoints: [ { x: 200, y: 300 + 260 * step / 12 } ]) }
    cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])

    sleep 1
    assert_selector "body[data-before-reload]", wait: 0
    assert_equal "idle", find("[data-pull-refresh-target=indicator]", visible: :all)["data-state"]
    assert_operator page.evaluate_script("document.querySelector('[data-pdf-reader-target=viewport]').scrollTop"), :<, before
  ensure
    cdp("Emulation.clearDeviceMetricsOverride")
    cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "a saved manual opens without asking for the PDF again, on the page of its link" do
    sign_in_as(users(:one))
    visit manuals_path
    within("[data-manual='lideres']") do
      click_button "Guardar para leer sin conexión"
      assert_text "Guardado para leer sin conexión"
    end

    lose_the_pdf
    visit read_manual_path(:lideres, pagina: 3)
    assert_selector "[data-page='3'] canvas"
    assert_selector "[data-pdf-reader-target='current']", text: "3"
  end

  test "opening a manual keeps it, and after it's replaced the older copy still opens if the new one can't be fetched" do
    sign_in_as(users(:one))
    visit read_manual_path(:lideres)
    assert_selector "[data-page='1'] canvas"
    visit manuals_path
    assert_selector "[data-manual='lideres'] [data-manual-copy-target='done']"

    Manual.for(:lideres).file.attach(io: file_fixture("manual.pdf").open, filename: "nuevo.pdf", content_type: "application/pdf")
    lose_the_pdf
    visit read_manual_path(:lideres)
    assert_selector "[data-pdf-reader-target='total']", text: "3"
  end

  test "a manual that can't be downloaded says so and can be tried again" do
    sign_in_as(users(:one))
    visit manuals_path
    lose_the_pdf
    click_button "Guardar para leer sin conexión"
    assert_text "No se pudo guardar. Revisa la señal e inténtalo de nuevo."
    assert_button "Guardar para leer sin conexión"
  end

  test "uploading a PDF shows its progress and then the manual is there" do
    sign_in_as(users(:one))
    visit manuals_path

    within "[data-manual='joven']" do
      attach_file "PDF del manual del joven", file_fixture("manual.pdf"), make_visible: true
    end
    assert_text "Manual del joven subido."
    assert_selector "[data-manual-link='joven']"
    assert Manual.for(:joven).available?
  end

  private
    def lose_the_pdf
      blob = Manual.for(:lideres).file.blob
      blob.service.delete(blob.key)
    end

    def cdp(command, **params)
      page.driver.browser.execute_cdp(command, **params)
    end
end
