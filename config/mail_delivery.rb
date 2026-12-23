require_relative "smtp_mail"
require_relative "apps_script_mail"

module MailDelivery
  def self.delivery_method
    AppsScriptMail.configured? ? :apps_script : :smtp
  end

  def self.configured?
    delivery_method == :apps_script || SmtpMail.configured?
  end

  def self.apply(config)
    config.action_mailer.delivery_method = delivery_method
    config.action_mailer.smtp_settings = SmtpMail.settings if delivery_method == :smtp
    config.action_mailer.raise_delivery_errors = true
    config.x.mailer_from = SmtpMail.from
    config.x.password_reset_emails = configured?
  end
end
