class ActivityReminder
  LEAD = 5.minutes
  SENDER_NAME = "Agenda".freeze

  def self.send_due(now: Time.current)
    return [] unless Activity.event_days.cover?(now.to_date)

    Activity.where(reminder_sent_at: nil, ends_at: now..(now + LEAD)).chronological.flat_map do |activity|
      new(activity, now).deliver
    end
  end

  def self.preview(day)
    Activity.where(ends_at: day.all_day).order(:ends_at, :id).flat_map do |activity|
      new(activity, activity.ends_at - LEAD).alerts.map { |alert| { at: activity.ends_at - LEAD, alert: alert } }
    end
  end

  def initialize(activity, now)
    @activity = activity
    @now = now
  end

  def deliver
    return [] unless claim

    alerts.each(&:save!)
  end

  def alerts
    groups.map { |next_activity, roles| build_alert(next_activity, roles) }
  end

  private
    attr_reader :activity, :now

    def claim
      Activity.where(id: activity.id, reminder_sent_at: nil).update_all(reminder_sent_at: now) == 1
    end

    def roles
      activity.audience_todos? ? Participant.rols.keys : activity.target_roles
    end

    def groups
      roles.group_by { |role| upcoming.find { |candidate| for_role?(candidate, role) } }
    end

    def upcoming
      @upcoming ||= Activity.where(starts_at: (now + 1.second)..activity.ends_at.end_of_day).where.not(id: activity.id).chronological.to_a
    end

    def for_role?(candidate, role)
      candidate.audience_todos? || candidate.target_roles.include?(role)
    end

    def build_alert(next_activity, group_roles)
      everyone = activity.audience_todos? && group_roles.sort == Participant.rols.keys.sort

      Alert.new(
        title: "En #{minutes_left} min termina: #{activity.title}",
        body: body_for(next_activity),
        audience: everyone ? :todos : :por_roles,
        target_roles: everyone ? [] : group_roles,
        priority: :informativa,
        source: :recordatorio,
        activity: next_activity || activity,
        sender_name: SENDER_NAME
      )
    end

    def minutes_left
      [ ((activity.ends_at - now) / 60).ceil, 1 ].max
    end

    def body_for(next_activity)
      return "Es la última actividad del día." unless next_activity

      [ "Sigue: #{next_activity.title}", SpanishDates.clock(next_activity.starts_at), next_activity.location.presence ].compact.join(" · ")
    end
end
