# Lo que muestra la pantalla de TV (TvScreensController) en un momento dado: la actividad en curso, las que siguen,
# la agenda del día y, mientras el registro de la llegada está activo, cuántos jóvenes llegaron. Sin nombres de nadie.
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

  # La agenda del día desde las dos últimas terminadas, hasta DAY_ROWS filas: lo de antes y lo de después se resume en
  # un número.
  def day_items
    @day_items ||= (finished.last(past_shown) + (activities - finished)).first(DAY_ROWS)
  end

  def earlier_count
    finished.size - finished.last(past_shown).size
  end

  def later_count
    activities.size - earlier_count - day_items.size
  end

  # La primera de mañana para todos: la pantalla la ven los jóvenes, no la reunión del staff de antes del alba.
  def next_day_activity
    @next_day_activity ||= Activity.audience_todos.where(starts_at: today.tomorrow.all_day).chronological.first
  end

  def event_day?
    today.between?(Rails.configuration.x.staff_start_on, Rails.configuration.x.agenda_end_on)
  end

  def days_to_event
    (Rails.configuration.x.staff_start_on - today).to_i
  end

  # Terminado el día, la lista muestra sus últimas actividades en vez de dos.
  def past_shown
    finished.size == activities.size ? DAY_ROWS : PAST_SHOWN
  end

  def registro?
    ScanWindow.active&.arrival? || false
  end

  def registro
    @registro ||= begin
      expected = Participant.joven.group(:stake).count
      arrived = Checkin.joins(:participant).merge(Participant.joven).group("participants.stake").count
      stakes = expected.keys.sort_by { |stake| -expected[stake] }.map do |stake|
        { name: stake ? Participant.stake_short_name(stake) : "Sin estaca", arrived: arrived[stake].to_i, expected: expected[stake] }
      end
      total = expected.values.sum
      done = arrived.values.sum
      { total: total, arrived: done, missing: [ total - done, 0 ].max, percent: total.positive? ? (done * 100.0 / total).floor : 0,
        stakes: stakes.select { |stake| stake[:expected].positive? } }
    end
  end
end
