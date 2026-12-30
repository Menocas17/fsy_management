class PreparationReminderJob < ApplicationJob
  queue_as :default

  def perform
    PreparationReminder.send_for_tomorrow
  end
end
