require "test_helper"

class ActivityReminderTest < ActiveSupport::TestCase
  setup do
    @day = Rails.configuration.x.event_start_on + 1
    Activity.delete_all
  end

  test "five minutes before an activity ends it tells everyone what comes next" do
    create_activity("Devocional", "08:00", "09:00")
    create_activity("Desayuno", "09:00", "10:00", location: "Comedor")

    alerts = ActivityReminder.send_due(now: at("08:55"))

    assert_equal 1, alerts.size
    alert = alerts.first
    assert_equal "En 5 min termina: Devocional", alert.title
    assert_equal "Sigue: Desayuno · 9:00 am · Comedor", alert.body
    assert alert.audience_todos?
    assert alert.source_recordatorio?
    assert_equal "Desayuno", alert.activity.title
  end

  test "it reminds only once and not too early" do
    activity = create_activity("Devocional", "08:00", "09:00")

    assert_empty ActivityReminder.send_due(now: at("08:50"))
    assert_equal 1, ActivityReminder.send_due(now: at("08:55")).size
    assert_empty ActivityReminder.send_due(now: at("08:56"))

    activity.reload.update!(end_time: "09:30", start_time: "08:00", date: @day.to_s)
    assert_equal 1, ActivityReminder.send_due(now: at("09:26")).size, "a new end time reminds again"
  end

  test "each role is told its own next activity" do
    create_activity("Clase", "10:00", "11:00")
    create_activity("Reunión de consejeros", "11:00", "11:30", audience: :por_roles, target_roles: %w[consejero])
    create_activity("Almuerzo", "11:30", "12:30")

    alerts = ActivityReminder.send_due(now: at("10:55"))

    counselors = alerts.find { |alert| alert.target_roles == %w[consejero] }
    assert_equal "Sigue: Reunión de consejeros · 11:00 am", counselors.body
    others = alerts - [ counselors ]
    assert_equal 1, others.size
    assert others.first.audience_por_roles?
    assert_not_includes others.first.target_roles, "consejero"
    assert_includes others.first.body, "Almuerzo"
  end

  test "the last activity of the day says so" do
    create_activity("Fogata", "20:00", "21:00")

    assert_equal "Es la última actividad del día.", ActivityReminder.send_due(now: at("20:56")).first.body
  end

  test "nothing outside the event days" do
    assert_empty ActivityReminder.send_due(now: Time.zone.parse("#{Activity.event_days.first - 1} 08:55"))
  end

  private
    def at(time)
      Time.zone.parse("#{@day} #{time}")
    end

    def create_activity(title, start_time, end_time, **attributes)
      Activity.create!({ title: title, date: @day.to_s, start_time: start_time, end_time: end_time }.merge(attributes))
    end
end
