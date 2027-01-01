require "application_system_test_case"

class NewYearGreetingTest < ApplicationSystemTestCase
  setup do
    Rails.configuration.x.new_year_greeting = true
    travel_to Time.zone.parse("2027-01-01 08:00")
    @clock = browser_clock(Time.current)
  end

  teardown do
    Rails.configuration.x.new_year_greeting = false
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @clock)
  end

  test "the greeting shows once, closes with a tap and doesn't come back" do
    sign_in_as(users(:one))
    assert_selector "dialog.new-year[open]", text: "¡Feliz"
    assert_eventually("el confeti se dibuja") { confetti? }
    click_on "Continuar"
    assert_no_selector "dialog.new-year[open]"

    visit dashboard_path
    sleep 1
    assert_no_selector "dialog.new-year[open]"
  end

  test "on a phone it fits the screen, without confetti when motion is reduced" do
    emulate_phone(width: 320, height: 568)
    emulate_motion("reduce")
    sign_in_as(users(:one))
    assert_selector "dialog.new-year[open]"
    sleep 1.2
    assert_not confetti?
    assert_equal [ 320, 568 ], evaluate_script("(({ width, height }) => [width, height])(document.querySelector('dialog.new-year').getBoundingClientRect())")
    assert evaluate_script("[...document.querySelectorAll('.new-year-digit')].every((digit) => digit.getBoundingClientRect().left >= 0 && digit.getBoundingClientRect().right <= 320)")
  end

  private
    def browser_clock(time)
      source = "{ const shift = #{(time.to_f * 1000).to_i} - Date.now(), now = Date.now.bind(Date); Date.now = () => now() + shift; }"
      page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: source)["identifier"]
    end

    def confetti?
      evaluate_script(<<~JS)
        (() => {
          const canvas = document.querySelector('dialog.new-year canvas');
          return canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height).data.some((value) => value > 0);
        })()
      JS
    end
end
