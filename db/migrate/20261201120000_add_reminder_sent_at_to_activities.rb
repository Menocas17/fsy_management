# El recordatorio de la agenda (ActivityReminder): cuándo se avisó que la actividad estaba por terminar, para
# avisarlo una sola vez. Se borra si cambia su hora de fin.
class AddReminderSentAtToActivities < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :reminder_sent_at, :datetime
  end
end
