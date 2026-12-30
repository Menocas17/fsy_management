require "application_system_test_case"

class PhoneKeyboardTest < ApplicationSystemTestCase
  setup { sign_in_as(users(:one)) }
  teardown { stop_emulating_phone }

  test "the bottom bar hides while the keyboard is open and comes back when it closes" do
    emulate_phone(height: 844)
    visit new_infirmary_visit_path
    assert_selector "[data-bottom-nav]"

    find("input[type=search]", match: :first).click
    emulate_phone(height: 480)
    assert_no_selector "[data-bottom-nav]"

    emulate_phone(height: 844)
    assert_selector "[data-bottom-nav]"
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
end
