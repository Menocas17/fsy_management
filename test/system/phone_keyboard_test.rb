require "application_system_test_case"

class PhoneKeyboardTest < ApplicationSystemTestCase
  setup { sign_in_as(users(:one)) }
  teardown { stop_emulating_phone }

  test "the bottom bar hides while the keyboard is open and comes back when it closes" do
    emulate_phone(height: 844)
    visit new_infirmary_visit_path
    assert_selector "[data-bottom-nav]"

    find("input[type=search]", match: :first).click
    open_keyboard
    assert_no_selector "[data-bottom-nav]"

    close_keyboard
    assert_selector "[data-bottom-nav]"
  end

  test "searching a medicine and closing the keyboard leaves the app in its place" do
    pharmacy = Inventory.create!(name: "Medicamentos", icon: "pill", color: "rose", infirmary: true)
    pharmacy.items.create!(name: "Loratadina 10 mg", unit: "tabletas").adjust!(delta: 4, participant: nil, reason: :inicial)
    assert InfirmaryVisit.admit_directly(participants(:juan), by: nil, reason: "fiebre").start
    emulate_phone(height: 844)
    visit infirmary_chart_path(participants(:juan))
    find("label", text: "Medicamento", match: :first).click

    find("[data-infirmary-note-target=query]").click
    open_keyboard
    execute_script("window.scrollTo(0, 9999)")
    find("[data-infirmary-note-target=query]").send_keys("lora")
    assert_no_selector "[data-bottom-nav]"
    assert_equal [ 0, 844 ], evaluate_script("[document.scrollingElement.scrollTop, Math.round(document.querySelector('main').parentElement.getBoundingClientRect().height)]"), "la app se movió o se achicó"
    assert_eventually("el teclado taparía la búsqueda") { evaluate_script("document.activeElement.getBoundingClientRect().bottom") < 844 * 0.4 }
    close_keyboard

    assert_selector "[data-bottom-nav]"
    assert_equal 0, evaluate_script("document.scrollingElement.scrollTop")
    assert_equal evaluate_script("innerHeight"), evaluate_script("Math.round(document.querySelector('[data-bottom-nav]').getBoundingClientRect().bottom)")
  end

  test "the infirmary chart never stretches the page, so the keyboard can't push it" do
    visit_record = InfirmaryVisit.admit_directly(participants(:juan), by: nil, reason: "fiebre")
    assert visit_record.start

    [ 320, 360, 390 ].each do |width|
      emulate_phone(width: width)
      visit infirmary_chart_path(participants(:juan))
      find("summary", text: "Signos vitales").click
      assert_equal evaluate_script("innerHeight"), evaluate_script("document.scrollingElement.scrollHeight")
      tops = %w[temperature heart_rate].map { |key| evaluate_script("document.getElementById('note_#{visit_record.id}_#{key}').getBoundingClientRect().top") }
      assert_equal tops.first, tops.last, "los signos vitales no quedan a la misma altura a #{width} px"
    end
  end

  private
    def open_keyboard
      visible_height(430)
    end

    def close_keyboard
      visible_height(844)
    end

    def visible_height(height)
      execute_script(<<~JS)
        Object.defineProperty(window.visualViewport, "height", { value: #{height}, configurable: true });
        window.visualViewport.dispatchEvent(new Event("resize"));
      JS
    end
end
