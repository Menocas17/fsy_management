class DocumentsMailer < ApplicationMailer
  def reminder(user, alerts)
    @user = user
    @alerts = alerts
    @title = alerts.one? ? alerts.first.title : "Faltan documentos en #{alerts.size} de tus estacas"
    mail subject: "[#{Rails.configuration.x.event_name}] #{@title}", to: user.email_address
  end
end
