require "test_helper"

class ActivityTest < ActiveSupport::TestCase
  setup do
    @first_day = Rails.configuration.x.event_start_on
    @day = @first_day + 1
  end

  test "builds its schedule from the date and the two times" do
    activity = build_activity(date: @day.to_s, start_time: "10:00", end_time: "12:30")

    assert activity.save
    assert_equal Time.zone.parse("#{@day} 10:00"), activity.starts_at
    assert_equal 150, activity.duration_minutes
    assert_equal "10:00 am – 12:30 pm", activity.time_range
  end

  test "the agenda reads hours from 1 to 12 with am/pm" do
    activity = build_activity(start_time: "00:15", end_time: "13:05")
    activity.valid?

    assert_equal "12:15 am – 1:05 pm", activity.time_range
    assert_equal "12 pm", SpanishDates.clock_hour(12)
    assert_equal "12 am", SpanishDates.clock_hour(0)
    assert_equal "7 pm", SpanishDates.clock_hour(19)
  end

  test "a transfer is its own grey type" do
    activity = create_activity(category: :traslado)

    assert_equal "Traslados", activity.category_label
    assert_includes activity.styles[:dot], "bg-ink-500"
  end

  test "refuses an end time that is not after the start" do
    assert_not build_activity(start_time: "10:00", end_time: "10:00").valid?
    assert_not build_activity(start_time: "10:00", end_time: "09:00").valid?
  end

  test "refuses a day outside the agenda: from the staff's Sunday to Friday" do
    assert_not build_activity(date: (Rails.configuration.x.staff_start_on - 1).to_s).valid?
    assert_not build_activity(date: (Rails.configuration.x.agenda_end_on + 1).to_s).valid?
    assert build_activity(date: Rails.configuration.x.staff_start_on.to_s).valid?
    assert build_activity(date: @first_day.to_s).valid?
  end

  test "what happens before the jóvenes arrive is for the staff only" do
    sunday = create_activity(date: Rails.configuration.x.staff_start_on.to_s)
    assert sunday.audience_por_roles?
    assert_equal Activity::STAFF_ROLES, sunday.target_roles

    narrowed = create_activity(date: Rails.configuration.x.staff_start_on.to_s, audience: :por_roles, target_roles: %w[consejero joven])
    assert_equal %w[consejero], narrowed.target_roles
    assert create_activity(date: @first_day.to_s).audience_todos?, "from Monday on it stays as written"
  end

  test "a joven's agenda starts on Monday, the staff's on Sunday" do
    sunday = create_activity(date: Rails.configuration.x.staff_start_on.to_s)
    monday = create_activity(date: @first_day.to_s)

    assert_equal @first_day, Activity.days_for(participants(:juan)).first
    assert_equal Rails.configuration.x.staff_start_on, Activity.days_for(participants(:maria)).first
    assert_equal [ monday ], Activity.visible_to(participants(:juan)).to_a
    assert_equal [ sunday, monday ], Activity.visible_to(participants(:maria)).chronological.to_a
  end

  test "role activities need at least one role" do
    assert_not build_activity(audience: :por_roles, target_roles: []).valid?
    assert build_activity(audience: :por_roles, target_roles: %w[logistica]).valid?
  end

  test "finds the activities of a day and of the whole event" do
    first = create_activity(date: @first_day.to_s)
    second = create_activity(date: @day.to_s)

    assert_equal [ first ], Activity.for_day(@first_day).to_a
    assert_equal [ first, second ], Activity.between(@first_day, Rails.configuration.x.event_end_on).to_a
  end

  test "each role reads its own note and managers read them all" do
    activity = create_activity(logistics_notes: "30 galones de pintura", counselors_notes: "Pasar lista",
                               youth_notes: "Llevar gorra")

    assert_equal [ "Logística" ], labels_for(activity, "logistica")
    assert_equal [ "Consejeros y coordinadores auxiliares" ], labels_for(activity, "consejero")
    assert_equal [ "Jóvenes" ], labels_for(activity, "joven")
    assert_equal [ "Logística", "Consejeros y coordinadores auxiliares", "Jóvenes" ], labels_for(activity, "coordinador")
    assert_equal 3, activity.notes_for(nil).size, "a superadmin reads every note"
  end

  private
    def build_activity(**attributes)
      Activity.new({ title: "Servicio comunitario", date: @day.to_s, start_time: "10:00", end_time: "12:30" }.merge(attributes))
    end

    def create_activity(**attributes)
      build_activity(**attributes).tap(&:save!)
    end

    def labels_for(activity, rol)
      activity.notes_for(Participant.new(rol: rol)).map { |note| note[:label] }
    end
end
