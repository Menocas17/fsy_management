class TvBoard
  UPCOMING = 3
  PAST_SHOWN = 2
  DAY_ROWS = 9

  attr_reader :now

  def initialize(now: Time.current)
    @now = now
  end

  def today
    now.to_date
  end

  def activities
    @activities ||= Activity.for_day(today).to_a
  end

  def current
    @current ||= activities.reverse.find { |activity| activity.starts_at <= now && activity.ends_at > now }
  end

  def upcoming
    activities.select { |activity| activity.starts_at > now }.first(UPCOMING)
  end

  def finished
    activities.select { |activity| activity.ends_at <= now && activity != current }
  end

  def day_items
    @day_items ||= (finished.last(past_shown) + (activities - finished)).first(DAY_ROWS)
  end

  def earlier_count
    finished.size - finished.last(past_shown).size
  end

  def later_count
    activities.size - earlier_count - day_items.size
  end

  # Solo las de todos: la pantalla la ven los jóvenes y la primera del día suele ser una reunión del staff.
  def next_day_activity
    @next_day_activity ||= Activity.audience_todos.where(starts_at: today.tomorrow.all_day).chronological.first
  end

  def event_day?
    today.between?(Rails.configuration.x.staff_start_on, Rails.configuration.x.agenda_end_on)
  end

  def days_to_event
    (Rails.configuration.x.staff_start_on - today).to_i
  end

  def past_shown
    finished.size == activities.size ? DAY_ROWS : PAST_SHOWN
  end

  def registro?
    registro_kind.present?
  end

  def registro_kind
    window = ScanWindow.active
    if window&.arrival? then :jovenes
    elsif window&.staff_arrival? then :staff
    end
  end

  def registro
    @registro ||= registro_kind == :staff ? staff_registro : jovenes_registro
  end

  private
    def jovenes_registro
      expected = Participant.joven.coming.group(:stake).count
      arrived = Checkin.joins(:participant).merge(Participant.joven).group("participants.stake").count
      rows = expected.keys.sort_by { |stake| -expected[stake] }.map do |stake|
        { name: stake ? Participant.stake_short_name(stake) : "Sin estaca", arrived: arrived[stake].to_i, expected: expected[stake] }
      end
      summary("de los jóvenes", rows)
    end

    def staff_registro
      rows = StaffProgress.staff_arrival.map { |group| { name: group[:label], arrived: group[:attended], expected: group[:expected] } }
      summary("del staff", rows)
    end

    def summary(who, rows)
      total = rows.sum { |row| row[:expected] }
      done = rows.sum { |row| row[:arrived] }
      { who: who, total: total, arrived: done, missing: [ total - done, 0 ].max,
        percent: total.positive? ? (done * 100.0 / total).floor : 0, rows: rows.select { |row| row[:expected].positive? } }
    end
end
