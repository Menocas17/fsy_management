class AlertsMailer < ApplicationMailer
  def critical(user, alert)
    @user = user
    @alert = alert
    mail subject: "[#{Rails.configuration.x.event_name}] #{alert.title}", to: user.email_address
  end
end
