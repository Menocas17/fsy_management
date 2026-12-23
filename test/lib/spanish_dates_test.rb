require "test_helper"

class SpanishDatesTest < ActiveSupport::TestCase
  test "span names the days of one month once, with the year at the end" do
    assert_equal "11 al 16 de enero de 2027", SpanishDates.span(Date.new(2027, 1, 11), Date.new(2027, 1, 16))
    assert_equal "11 al 16 de enero", SpanishDates.span(Date.new(2027, 1, 11), Date.new(2027, 1, 16), year: false)
  end

  test "span across months or years names both" do
    assert_equal "28 de enero al 2 de febrero de 2027", SpanishDates.span(Date.new(2027, 1, 28), Date.new(2027, 2, 2))
    assert_equal "30 de diciembre de 2026 al 3 de enero de 2027", SpanishDates.span(Date.new(2026, 12, 30), Date.new(2027, 1, 3))
  end
end
