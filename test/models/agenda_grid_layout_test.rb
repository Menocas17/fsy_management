require "test_helper"

class AgendaGridLayoutTest < ActiveSupport::TestCase
  Item = Struct.new(:id, :day, :starts_at, :ends_at)

  setup do
    @day = Date.new(2026, 7, 13)
    @other_day = @day + 1
  end

  test "a short activity never runs into the next one" do
    transfer = item(1, @day, "7:00", "7:10")
    breakfast = item(2, @day, "7:10", "8:00")
    layout = AgendaGridLayout.new({ @day => [ transfer, breakfast ] }, (6..9).to_a)

    assert_operator layout.block(transfer).height, :>=, AgendaGridLayout::MIN_BLOCK - AgendaGridLayout::GAP
    assert_operator layout.block(transfer).top + layout.block(transfer).height, :<=, layout.block(breakfast).top
  end

  test "the stretched scale is the same for every day, so the hours stay aligned" do
    layout = AgendaGridLayout.new({ @day => [ item(1, @day, "7:00", "7:10") ], @other_day => [ item(2, @other_day, "8:00", "9:00") ] }, (6..9).to_a)

    assert_operator layout.hour_height(7), :>, 64
    assert_in_delta 64, layout.hour_height(8), 0.01
    assert_equal layout.block(item(2, @other_day, "8:00", "9:00")).top, (64 + layout.hour_height(7) + 2).round
  end

  test "activities at the same time go side by side" do
    a = item(1, @day, "9:00", "10:00")
    b = item(2, @day, "9:30", "10:30")
    c = item(3, @day, "11:00", "12:00")
    layout = AgendaGridLayout.new({ @day => [ a, b, c ] }, (8..12).to_a)

    assert_equal [ 0, 2 ], [ layout.block(a).lane, layout.block(a).lanes ]
    assert_equal [ 1, 2 ], [ layout.block(b).lane, layout.block(b).lanes ]
    assert_equal [ 0, 1 ], [ layout.block(c).lane, layout.block(c).lanes ]
  end

  test "an activity ending at midnight fits the last hour" do
    late = Item.new(1, @day, Time.zone.parse("#{@day} 23:00"), Time.zone.parse("#{@other_day} 00:00"))
    layout = AgendaGridLayout.new({ @day => [ late ] }, (7..23).to_a)

    assert_equal layout.total_height - 2, layout.block(late).top + layout.block(late).height
  end

  private
    def item(id, day, from, to)
      Item.new(id, day, Time.zone.parse("#{day} #{from}"), Time.zone.parse("#{day} #{to}"))
    end
end
