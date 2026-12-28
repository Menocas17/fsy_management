class DocumentReminderJob < ApplicationJob
  queue_as :default

  def perform
    DocumentNotifier.daily_reminder
  end
end
