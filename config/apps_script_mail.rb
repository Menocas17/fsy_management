module AppsScriptMail
  def self.settings
    {
      url: ENV["MAIL_RELAY_URL"].presence,
      secret: ENV["MAIL_RELAY_SECRET"].presence
    }
  end

  def self.configured?
    settings.values.all?(&:present?)
  end
end
