class LetTheHotelWriteActivityNotes < ActiveRecord::Migration[8.1]
  def change
    change_column_null :activity_notes, :participant_id, true
    add_index :activity_notes, :activity_id, unique: true, where: "participant_id IS NULL", name: "index_activity_notes_on_activity_id_for_the_hotel"
  end
end
