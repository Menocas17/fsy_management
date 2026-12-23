module DashboardHelper
  def countdown_start_on(participant = Current.user&.participant)
    config = Rails.configuration.x
    participant&.joven? ? config.event_start_on : config.staff_start_on
  end

  def event_start_at
    start_on = countdown_start_on
    Time.zone.local(start_on.year, start_on.month, start_on.day, Rails.configuration.x.event_start_hour)
  end

  def event_countdown(now = Time.current)
    remaining = [ (event_start_at - now).to_i, 0 ].max

    {
      days: remaining / 86_400,
      hours: (remaining % 86_400) / 3600,
      minutes: (remaining % 3600) / 60,
      seconds: remaining % 60,
      started: remaining.zero?
    }
  end

  def my_company_link
    participant = Current.user&.participant
    return nil if participant.nil?

    case participant.rol.to_s
    when "auxiliar", "consejero_asistente"
      return nil if Current.user.company_hidden?

      auxiliar_company = participant.auxiliar_scope[:auxiliar_company]
      auxiliar_company && auxiliar_company_path(auxiliar_company, volver: dashboard_path)
    when "consejero"
      company = participant.counselor_scope.first
      company && company_path(company, volver: dashboard_path)
    when "joven"
      participant.company_id && my_company_path
    else
      participant.company && company_path(participant.company, volver: dashboard_path)
    end
  end

  def event_week?(participant = Current.user&.participant)
    config = Rails.configuration.x
    first_day = participant&.joven? ? config.event_start_on : config.staff_start_on
    Date.current.between?(first_day, config.agenda_end_on)
  end

  def event_day_label(date = Date.current)
    "Día #{(date - Rails.configuration.x.staff_start_on).to_i} · #{SpanishDates.long(date, capitalize: false)}"
  end

  def minutes_label(to, from = Time.current)
    minutes = [ ((to - from) / 60.0).ceil, 1 ].max
    minutes < 60 ? "#{minutes} min" : [ "#{minutes / 60} h", ("#{minutes % 60} min" if (minutes % 60).positive?) ].compact.join(" ")
  end

  def activity_progress(activity, now = Time.current)
    total = activity.ends_at - activity.starts_at
    return 100 unless total.positive?

    (((now - activity.starts_at) / total) * 100).clamp(0, 100).round
  end

  def after_now_items(activities, now = Time.current)
    activities.map do |activity|
      day = activity.starts_at.to_date
      when_label = if day == now.to_date
        activity.starts_at - now <= 3.hours ? "en #{minutes_label(activity.starts_at, now)}" : SpanishDates.clock(activity.starts_at)
      elsif day == now.to_date + 1
        "Mañana"
      else
        SpanishDates.long(day)
      end
      { key: "activity-#{activity.id}", title: activity.title, when: when_label,
        meta: [ SpanishDates.clock(activity.starts_at), activity.location.presence ].compact.join(" · "),
        url: agenda_path(date: day, activity_id: activity.id) }
    end
  end

  def next_up_items(next_activities)
    items = if event_in_progress?
      next_activities.map do |activity|
        { key: "activity-#{activity.id}", eyebrow: "Agenda", title: activity.title,
          meta: [ SpanishDates.long(activity.starts_at.to_date), activity.time_range, activity.location.presence ].compact.join(" · "),
          days: days_until(activity.starts_at.to_date), icon: "calendar-days", tone: :primary,
          url: agenda_path(date: activity.starts_at.to_date, activity_id: activity.id) }
      end
    else
      trainings = (Current.user&.participant&.joven? ? [] : next_trainings).map do |training|
        { key: "training-#{training.held_on}", eyebrow: "Capacitación", title: SpanishDates.long(training.held_on),
          meta: [ training.name, training.location.presence ].compact.join(" · "), days: days_until(training.held_on),
          icon: "graduation-cap", tone: :amber,
          url: agenda_training_path(training, volver: return_here) }
      end
      start_on = countdown_start_on
      trainings + [ { key: "event", eyebrow: Rails.configuration.x.event_name, title: "Comienza el evento",
                      meta: "#{SpanishDates.long(start_on)} de #{start_on.year} · Managua-Caribe",
                      days: days_until(start_on), chip: event_countdown_label, icon: "party-popper", tone: :indigo, url: agenda_path } ]
    end
    items.first(3).each { |item| item[:chip] = countdown_label(item[:days]) unless item.key?(:chip) }
  end

  def next_trainings(limit = 2)
    Training.upcoming.limit(limit).to_a
  end

  def event_in_progress?
    Date.current.between?(Rails.configuration.x.event_start_on, Rails.configuration.x.event_end_on)
  end

  def days_until(date)
    (date - Date.current).to_i
  end

  def countdown_label(days)
    case days
    when ..-1 then nil
    when 0 then "Es hoy"
    when 1 then "Falta 1 día"
    else "Faltan #{days} días"
    end
  end

  def event_countdown_label(now = Time.current)
    countdown = event_countdown(now)
    return if countdown[:started]
    return (event_start_at.to_date == now.to_date ? "Es hoy" : "Mañana") if countdown[:days].zero?

    countdown[:days] == 1 ? "Falta 1 día" : "Faltan #{countdown[:days]} días"
  end

  def event_start_label
    start_on = countdown_start_on
    "#{SpanishDates.long(start_on, capitalize: false)} de #{start_on.year}"
  end

  def simple_kpi_url(link)
    user = Current.user
    case link
    when :my_company then my_company_link
    when :participants then participants_path
    when :staff then staff_participants_path
    when :infirmary then infirmary_visits_path if user.infirmary_viewer? && (user.infirmary_operator? || !user.jovenes_hidden?)
    when :night_attendance then night_attendance_nav_item&.dig(:url)
    when :my_night_list
      lists = own_night_attendance_lists
      if lists.one?
        company, gender = lists.first
        company_night_attendance_path(company, genero: gender, volver: dashboard_path)
      else
        night_attendance_nav_item&.dig(:url)
      end
    when :checkins then checkins_path if user.checkin_registrar?
    when :inventories then inventories_path if user.inventory_member?
    when :logistics_areas then logistics_areas_path if user.logistics_areas_manager?
    when :finances then finances_path if user.finance_viewer?
    end
  end
end
