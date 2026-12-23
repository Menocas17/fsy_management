module SmtpMail
  def self.settings
    {
      address: ENV.fetch("SMTP_ADDRESS", "smtp-relay.brevo.com"),
      port: ENV.fetch("SMTP_PORT", 2525).to_i,
      user_name: ENV["SMTP_USERNAME"],
      password: ENV["SMTP_PASSWORD"],
      authentication: :plain,
      enable_starttls_auto: true,
      open_timeout: 10,
      read_timeout: 15
    }
  end

  def self.from
    ENV["MAILER_FROM"].presence
  end

  def self.configured?
    [ settings[:user_name], settings[:password], from ].all?(&:present?)
  end
end
