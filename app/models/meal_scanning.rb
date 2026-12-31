module MealScanning
  KEY = "comidas_con_gafete".freeze
  CLOSED_AT_KEY = "comidas_con_gafete_hasta".freeze

  def self.enabled? = AppSetting[KEY] == "1"

  def self.set!(enabled)
    AppSetting.transaction do
      AppSetting[KEY] = enabled ? "1" : "0"
      AppSetting[CLOSED_AT_KEY] = Time.current.iso8601 unless enabled
    end
  end

  def self.accepts?(time)
    return true if enabled?

    closed_at = AppSetting[CLOSED_AT_KEY].presence
    closed_at.present? && time <= Time.zone.parse(closed_at)
  end
end
