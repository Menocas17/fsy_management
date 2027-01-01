require "test_helper"

class NewYearGreetingTest < ActionDispatch::IntegrationTest
  setup { Rails.configuration.x.new_year_greeting = true }
  teardown { Rails.configuration.x.new_year_greeting = false }

  test "it greets only on January 1, in the event's time zone" do
    { "2026-12-31 23:59" => 0, "2027-01-01 00:00" => 1, "2027-01-01 23:59" => 1, "2027-01-02 00:00" => 0 }.each do |time, count|
      travel_to Time.zone.parse(time) do
        sign_in_as(users(:one))
        get dashboard_path
        assert_select "dialog[data-controller='new-year']", count: count, message: time
      end
    end
  end

  test "signed out there is no greeting" do
    travel_to Time.zone.parse("2027-01-01 08:00") do
      get new_session_path
      assert_response :success
      assert_select "dialog[data-controller='new-year']", count: 0
    end
  end
end
