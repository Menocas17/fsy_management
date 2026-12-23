module SpanishDates
  DAY_NAMES = %w[domingo lunes martes miércoles jueves viernes sábado].freeze
  DAY_ABBR = %w[Dom Lun Mar Mié Jue Vie Sáb].freeze
  MONTH_NAMES = %w[enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre].freeze

  module_function

  def long(date, capitalize: true)
    day = DAY_NAMES[date.wday]
    "#{capitalize ? day.capitalize : day} #{date.day} de #{MONTH_NAMES[date.month - 1]}"
  end

  def full(date)
    "#{date.day} de #{MONTH_NAMES[date.month - 1]} de #{date.year}"
  end

  def abbr(date)
    DAY_ABBR[date.wday]
  end

  def month(date)
    MONTH_NAMES[date.month - 1]
  end

  def short_with_time(time)
    zoned = time.in_time_zone
    "#{zoned.day} de #{MONTH_NAMES[zoned.month - 1]}, #{zoned.strftime('%H:%M')}"
  end

  def clock(time)
    time.strftime("%-l:%M %P")
  end

  def clock_hour(hour)
    "#{(hour % 12).zero? ? 12 : hour % 12} #{hour < 12 ? 'am' : 'pm'}"
  end

  def span(first_day, last_day, year: true)
    first = first_day.month == last_day.month ? first_day.day.to_s : "#{first_day.day} de #{month(first_day)}"
    first += " de #{first_day.year}" if year && first_day.year != last_day.year
    "#{first} al #{last_day.day} de #{month(last_day)}#{" de #{last_day.year}" if year}"
  end

  def range(first_day, last_day)
    if first_day.month == last_day.month
      "#{first_day.day} – #{last_day.day} de #{month(first_day)}, #{last_day.year}"
    else
      "#{first_day.day} de #{month(first_day)} – #{last_day.day} de #{month(last_day)}, #{last_day.year}"
    end
  end
end
