class DocumentReminderJob < ApplicationJob
  queue_as :default

  def perform
    DocumentNotifier.send_reminder
  end
end
