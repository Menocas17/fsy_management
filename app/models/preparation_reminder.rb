class PreparationReminder
  SENDER_NAME = "Agenda".freeze
  LAST_KEY = "preparacion_recordatorio_dia".freeze
  SHOWN = 4

  def self.send_for_tomorrow(today = Date.current)
    day = today + 1
    return [] if !Activity.event_days.cover?(day) || AppSetting[LAST_KEY] == day.iso8601

    AppSetting[LAST_KEY] = day.iso8601
    new(day).alerts.each(&:save!)
  end

  def initialize(day)
    @day = day
  end

  def alerts
    preparation_alerts + joven_alerts
  end

  private
    def preparation_alerts
      groups.filter_map do |people|
        pending = pending_for(people.first)
        build_alert(people, pending) if pending.any?
      end
    end

    def joven_alerts
      leads = ActivityLead.joins(:activity).merge(Activity.company_lead_joven.for_day(@day)).includes(:activity, :participant)
      leads.select { |lead| lead.participant&.company_id == lead.company_id && !lead.participant.not_coming? }.map do |lead|
        alert([ lead.participant ], title: "Mañana te toca: #{lead.activity.title}",
              body: "#{[ lead.activity.time_range, lead.activity.location.presence ].compact.join(" · ")}. Tus consejeros te eligieron para darla en tu compañía.")
      end
    end

    def groups
      Participant.where(rol: User::PREPARER_ROLES).order(:id).group_by { |person| TaskCheck.shared_company_id(person) || person.id }.values
    end

    def pending_for(person)
      tasks = tasks_by_role[person.rol] ||= ActivityTask.for_day(@day, person)
      done = TaskCheck.kept_by(person).where(activity_task: tasks, done: true).pluck(:activity_task_id)
      tasks.reject { |task| done.include?(task.id) }
    end

    def tasks_by_role
      @tasks_by_role ||= {}
    end

    def build_alert(people, pending)
      lines = pending.first(SHOWN).map { |task| "#{task.activity.title}: #{task.text}" }
      lines << "Y #{pending.size - SHOWN} más." if pending.size > SHOWN
      alert(people, title: pending.one? ? "Para mañana falta preparar 1 cosa" : "Para mañana falta preparar #{pending.size} cosas", body: lines.join("\n"))
    end

    def alert(people, title:, body:)
      Alert.new(
        title: title.truncate(120), body: body, audience: :personas, recipient_ids: people.map(&:id), priority: :informativa,
        source: :preparacion, sender_name: SENDER_NAME,
        link_path: Rails.application.routes.url_helpers.agenda_path(date: @day, view: "dia")
      )
    end
end
