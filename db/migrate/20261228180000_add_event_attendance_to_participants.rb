class AddEventAttendanceToParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :participants, :event_attendance, :integer
    add_column :participants, :event_attendance_at, :datetime
    add_column :participants, :event_attendance_by, :string
  end
end
