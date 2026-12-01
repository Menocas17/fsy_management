# Cada minuto (config/recurring.yml): los recordatorios de las actividades que terminan en 5 minutos.
class ActivityReminderJob < ApplicationJob
  queue_as :default

  def perform
    ActivityReminder.send_due
  end
end
