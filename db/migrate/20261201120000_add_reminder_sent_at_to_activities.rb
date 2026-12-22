class AddReminderSentAtToActivities < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :reminder_sent_at, :datetime
  end
end
