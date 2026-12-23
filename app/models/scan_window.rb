class ScanWindow
  ACTIVE_KEY = "active_scan"
  ACTIVE_SINCE_KEY = "active_scan_since"
  PREVIOUS_KEY = "previous_scan"

  attr_reader :key

  def self.arrival
    new("arrival")
  end

  def self.staff_arrival
    new("staff_arrival")
  end

  def self.from_key(key)
    case key.to_s
    when "arrival" then arrival
    when "staff_arrival" then staff_arrival
    when /\Atraining:/ then (training = Training.find_by(id: key.to_s.delete_prefix("training:"))) && self.for(training)
    end
  end

  def self.for(training)
    training ? new("training:#{training.id}") : arrival
  end

  def self.active
    key = AppSetting[ACTIVE_KEY].presence
    new(key) if key
  end

  def self.active_training
    id = active&.training_id
    Training.find_by(id: id) if id
  end

  ARRIVAL_ACTIONS = %w[arrival_scan_opened arrival_scan_closed].freeze
  STAFF_ARRIVAL_ACTIONS = %w[staff_arrival_scan_opened staff_arrival_scan_closed].freeze

  def self.last_arrival_change
    AuditLog.where(action: ARRIVAL_ACTIONS).recent.first
  end

  def self.last_staff_arrival_change
    AuditLog.where(action: STAFF_ARRIVAL_ACTIONS).recent.first
  end

  def self.activate!(window)
    AppSetting.transaction do
      current = active
      if current && current.key != window&.key
        AppSetting[PREVIOUS_KEY] = [ current.key, AppSetting[ACTIVE_SINCE_KEY], Time.current.iso8601 ].join("|")
      end
      AppSetting[ACTIVE_KEY] = window&.key.to_s
      AppSetting[ACTIVE_SINCE_KEY] = Time.current.iso8601 unless current&.key == window&.key
    end
  end

  def initialize(key)
    @key = key
  end

  def arrival?
    key == "arrival"
  end

  def staff_arrival?
    key == "staff_arrival"
  end

  def training_id
    key.delete_prefix("training:") if key.start_with?("training:")
  end

  def name
    if arrival? then "la llegada de los jóvenes"
    elsif staff_arrival? then "la llegada del staff"
    else Training.find_by(id: training_id)&.name
    end
  end

  def active?
    AppSetting[ACTIVE_KEY] == key
  end

  def open?(at = Time.current)
    return true if active?

    previous_key, from, to = AppSetting[PREVIOUS_KEY].to_s.split("|")
    previous_key == key && from.present? && to.present? && at.between?(Time.zone.parse(from), Time.zone.parse(to))
  end

  def closed_reason
    "No está activo. Lo activa el director de logística o el administrador desde Configuración."
  end
end
