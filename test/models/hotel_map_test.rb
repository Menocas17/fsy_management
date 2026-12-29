require "test_helper"

class HotelMapTest < ActiveSupport::TestCase
  test "every room of the hotel layout has its place on the plan, 165 included" do
    layout = YAML.load_file(Hallway::LAYOUT_FILE).fetch("hallways").values.flat_map { |numbers| Hallway.parse_numbers(numbers) }
    map = HotelMap.current

    assert_empty layout.reject { |number| map.include?(number) }
    assert_equal layout.sort, map.rooms.map(&:number).sort
    assert map.include?("165")
  end

  test "the plan has its layers, hallways and references" do
    map = HotelMap.current

    assert_equal HotelMap::LAYERS, map.layers.keys
    assert map.walks.all? { |walk| walk["d"].start_with?("M") && walk["width"].positive? }
    assert_equal %w[divider court street], map.lines.map { |line| line["kind"] }
    assert_includes map.walks.first["d"], "A", "los andenes de las alas A son arcos de verdad"
    assert_equal YAML.load_file(Hallway::LAYOUT_FILE).fetch("hallways").keys.sort, map.hallways.keys.sort
    assert map.places.all? { |place| HotelMap::PLACE_KINDS.key?(place.kind) }
    assert map.block(map.blocks.first.code)
    assert_match(/\A\h{12}\z/, map.version)
  end

  test "195 and 196 are next to each other" do
    one, other = HotelMap.current.room("195"), HotelMap.current.room("196")
    assert_operator Math.hypot(one.x - other.x, one.y - other.y), :<, 40
    assert_in_delta one.y, other.y, 1
  end
end
