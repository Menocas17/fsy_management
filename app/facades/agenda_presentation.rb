class AgendaPresentation
  GENERAL = "general".freeze
  GROUP_LABELS = { "consejeros" => "Consejeros", "logistica" => "Logística", "jovenes" => "Jóvenes" }.freeze
  GROUP_ROLES = Activity::ROLE_NOTES.values.to_h { |meta| [ meta[:group], meta[:roles] ] }.freeze

  def initialize(viewer:)
    @viewer = viewer
  end

  def days
    @days ||= Activity.between(Activity.event_days.first, Activity.event_days.last)
                      .includes(:responsibles).group_by(&:day)
  end

  def starting_day(date)
    day = Date.parse(date.to_s)
    days.key?(day) ? day : days.keys.first
  rescue Date::Error
    days.keys.first
  end

  def groups
    { GENERAL => "General" }.merge(GROUP_LABELS)
  end

  def groups_for(activity)
    [ GENERAL ] + GROUP_ROLES.filter_map do |group, roles|
      group if activity.audience_todos? || activity.target_roles.intersect?(roles)
    end
  end

  def notes_for(activity)
    return activity.notes_for(nil) if @viewer.full_access?

    readable = activity.notes_for(@viewer.participant) + activity.notes_for(nil).select { |note| note[:group] == "jovenes" }
    readable.uniq { |note| note[:group] }
  end
end
