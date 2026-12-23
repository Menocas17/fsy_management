module TvScreen
  KEY = "pantalla_token".freeze

  def self.token
    AppSetting[KEY].presence
  end

  def self.valid?(given)
    token.present? && given.present? && ActiveSupport::SecurityUtils.secure_compare(token, given.to_s)
  end

  def self.regenerate!
    AppSetting[KEY] = SecureRandom.urlsafe_base64(24)
  end
end
