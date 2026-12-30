class DayShift
  Stale = Class.new(StandardError)
  Row = Data.define(:activity, :starts_at, :ends_at, :fixed, :clashes) do
    def moves?
      starts_at != activity.starts_at || ends_at != activity.ends_at
    end

    def time_range
      "#{SpanishDates.clock(starts_at)} – #{SpanishDates.clock(ends_at)}"
    end
  end

  MINUTES = [ 5, 10, 15, 20, 30, 45 ].freeze
  DEFAULT_MINUTES = 10
  DIRECTIONS = { "atrasar" => 1, "adelantar" => -1 }.freeze
  LISTED = 4

  attr_reader :from, :minutes, :direction, :fixed_ids

  def self.candidates(day, now: Time.current)
    Activity.for_day(day).where(ends_at: now..)
  end

  def initialize(from:, minutes: DEFAULT_MINUTES, direction: "atrasar", fixed_ids: [], now: Time.current)
    @from = from
    @minutes = MINUTES.include?(minutes.to_i) ? minutes.to_i : DEFAULT_MINUTES
    @direction = DIRECTIONS.key?(direction) ? direction : "atrasar"
    @fixed_ids = Array(fixed_ids).map(&:to_s) - [ from.id ]
    @now = now
  end

  def day
    from.day
  end

  def started?
    from.starts_at <= @now
  end

  def rows
    @rows ||= begin
      times = affected.to_h { |activity| [ activity.id, new_times(activity) ] }
      affected.map do |activity|
        starts_at, ends_at = times[activity.id]
        Row.new(activity:, starts_at:, ends_at:, fixed: fixed?(activity), clashes: clashes(activity, times))
      end
    end
  end

  def moved
    rows.select(&:moves?)
  end

  def problem
    midnight = day.next_day.beginning_of_day
    moved.each do |row|
      name = "«#{row.activity.title}»"
      return "#{name} empezaría después de medianoche." if row.starts_at >= midnight
      return "#{name} empezaría el día anterior." if row.starts_at < day.beginning_of_day
      return "#{name} terminaría antes de empezar." if row.ends_at <= row.starts_at
      return "#{name} terminaría en una hora que ya pasó." if row.ends_at < @now
      return "#{name} empezaría en una hora que ya pasó." if row.starts_at < @now && row.activity.starts_at > @now
    end
    nil
  end

  def digest
    Digest::SHA256.hexdigest((day_activities.map { |activity| [ activity.id, activity.starts_at.to_i, activity.ends_at.to_i ] } +
                              rows.map { |row| [ row.activity.id, row.starts_at.to_i, row.ends_at.to_i ] }).to_json)
  end

  # Dos personas pueden correr el mismo día a la vez: con el candado, la segunda encuentra otra huella y no lo corre dos veces.
  def apply!(digest:, user:, reason: nil)
    Activity.transaction do
      @day_activities = Activity.for_day(day).lock.to_a
      @from = @day_activities.find { |activity| activity.id == from.id } or raise Stale
      @rows = nil
      raise Stale if problem || !ActiveSupport::SecurityUtils.secure_compare(self.digest, digest.to_s)

      build_alert(user, reason).tap do |alert|
        moved.each { |row| row.activity.update!(starts_at: row.starts_at, ends_at: row.ends_at) }
        alert.save!
      end
    end
  end

  def summary
    "#{direction == "atrasar" ? "Atrasó" : "Adelantó"} #{minutes} minutos el #{SpanishDates.long(day, capitalize: false)} desde «#{from.title}»"
  end

  private
    def day_activities
      @day_activities ||= Activity.for_day(day).to_a
    end

    def affected
      day_activities.select do |activity|
        activity.id == from.id || (started? ? activity.starts_at > @now : activity.starts_at >= from.starts_at)
      end
    end

    def fixed?(activity)
      fixed_ids.include?(activity.id)
    end

    def new_times(activity)
      return [ activity.starts_at, activity.ends_at ] if fixed?(activity)

      offset = (minutes * DIRECTIONS.fetch(direction)).minutes
      starts_at = activity.id == from.id && started? ? activity.starts_at : activity.starts_at + offset
      [ starts_at, [ activity.ends_at + offset, day.next_day.beginning_of_day ].min ]
    end

    def clashes(activity, times)
      day_activities.select do |other|
        next if other.id == activity.id || (roles_of(activity) & roles_of(other)).empty?

        before = overlap?([ activity.starts_at, activity.ends_at ], [ other.starts_at, other.ends_at ])
        !before && overlap?(times[activity.id], times.fetch(other.id, [ other.starts_at, other.ends_at ]))
      end
    end

    def overlap?(one, other)
      one.first < other.last && other.first < one.last
    end

    def roles_of(activity)
      activity.audience_todos? ? Participant.rols.keys : activity.target_roles
    end

    def build_alert(user, reason)
      everyone = moved.any? { |row| row.activity.audience_todos? }

      Alert.new(
        title: "El horario se #{direction == "atrasar" ? "atrasa" : "adelanta"} #{minutes} minutos",
        body: alert_body(everyone, reason),
        audience: everyone ? :todos : :por_roles,
        target_roles: everyone ? [] : moved.flat_map { |row| row.activity.target_roles }.uniq,
        priority: :importante,
        source: :agenda,
        activity: told(moved, everyone).first.activity,
        sender: user&.participant,
        sender_name: user&.participant&.full_name || "Administrador del sistema"
      )
    end

    def alert_body(everyone, reason)
      listed = told(moved, everyone)
      times = listed.first(LISTED).map { |row| alert_time(row) }
      times << "y #{listed.size - LISTED} más en la agenda" if listed.size > LISTED
      fixed = told(rows.select(&:fixed), everyone).map { |row| "#{row.activity.title}, #{SpanishDates.clock(row.starts_at)}" }

      [ reason.to_s.squish.presence, "#{SpanishDates.long(day)}: #{times.join(" · ")}.",
        ("Se queda a su hora: #{fixed.join(" · ")}." if fixed.any?) ].compact.join("\n")
    end

    def alert_time(row)
      ongoing = row.starts_at == row.activity.starts_at
      "#{row.activity.title} #{ongoing ? "termina" : "empieza"} #{SpanishDates.clock(ongoing ? row.ends_at : row.starts_at)}"
    end

    def told(rows, everyone)
      everyone ? rows.select { |row| row.activity.audience_todos? } : rows
    end
end
