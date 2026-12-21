require "test_helper"

class HotelMapSmoothPathTest < ActiveSupport::TestCase
  test "a building keeps its square corners" do
    assert_equal "M0 0L100 0L100 50L0 50Z", HotelMap::SmoothPath.call("M0 0L50 0L100 0L100 50L0 50Z", tolerance: 1.4)
  end

  test "a stair-stepped circle comes out as curves, with the steps gone" do
    ring = (0...36).map { |step| angle = step * 10 * Math::PI / 180; "#{(50 + 40 * Math.cos(angle)).round} #{(50 + 40 * Math.sin(angle)).round}" }
    smooth = HotelMap::SmoothPath.call("M#{ring.join("L")}Z", tolerance: 1.4)

    assert_no_match(/L\d+ \d+L/, smooth, "no straight steps left between points")
    assert_operator smooth.scan("Q").size, :>=, 8
  end

  test "every layer of the plan is drawn smoothed" do
    map = HotelMap.current

    assert_equal map.layers.keys, map.smooth_layers.keys
    assert(map.smooth_layers.values.all? { |path| path.start_with?("M") && path.end_with?("Z") })
    assert_includes map.smooth_layers["gray"], "Q"
  end
end
