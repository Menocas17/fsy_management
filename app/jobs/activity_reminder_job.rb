class ActivityReminderJob < ApplicationJob
  queue_as :default

  def perform
    ActivityReminder.send_due
  end
end
