require "test_helper"

class TimeInputTest < ActionView::TestCase
  include UiHelper
  include RailsIcons::Helpers::IconHelper

  test "shows a 24-hour time as hour, minutes and am/pm, and keeps sending it as HH:MM" do
    render inline: time_input("activity[start_time]", "16:10", id: "activity_start_time", label: "inicio")

    assert_select "input[type=hidden][name='activity[start_time]'][id=activity_start_time][value='16:10']"
    assert_select "select[data-time-input-target=hour] option[selected][value='4']"
    assert_select "select[data-time-input-target=minute] option[selected][value='10']"
    assert_select "select[data-time-input-target=meridiem] option[selected][value='pm']"
    assert_select "select[aria-label='Hora de inicio']"
  end

  test "midnight and noon are 12 am and 12 pm, and an off-step minute stays" do
    render inline: time_input("activity[end_time]", "00:07")
    assert_select "select[data-time-input-target=hour] option[selected][value='12']"
    assert_select "select[data-time-input-target=minute] option[selected][value='7']"
    assert_select "select[data-time-input-target=meridiem] option[selected][value='am']"

    render inline: time_input("activity[end_time]", "12:00")
    assert_select "select[data-time-input-target=meridiem] option[selected][value='pm']"
  end
end
