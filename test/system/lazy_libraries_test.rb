require "application_system_test_case"

class LazyLibrariesTest < ApplicationSystemTestCase
  setup { sign_in_as users(:one) }

  test "the dashboard charts draw (and grow) once they come into view" do
    chart = find("[data-controller~='chart']", match: :first)
    assert_no_selector "[data-controller~='chart'] .apexcharts-canvas", wait: 1

    scroll_to chart, align: :center
    assert_selector "[data-controller~='chart'] .apexcharts-canvas", minimum: 1
  end

  test "pages without charts or cameras do not download those libraries" do
    visit scan_path

    assert_no_selector "link[rel=modulepreload][href*='apexcharts']", visible: :all
    assert_no_selector "link[rel=modulepreload][href*='jsqr']", visible: :all
    assert_equal "function", evaluate_async_script(<<~JS)
      const done = arguments[0]
      import("jsqr").then((module) => done(typeof module.default))
    JS
  end
end
