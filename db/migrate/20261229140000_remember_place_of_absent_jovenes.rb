class RememberPlaceOfAbsentJovenes < ActiveRecord::Migration[8.1]
  def up
    add_reference :participants, :left_company, type: :uuid, foreign_key: { to_table: :companies, on_delete: :nullify }
    add_column :participants, :left_room, :string

    execute <<~SQL.squish
      UPDATE participants SET event_attendance = 0, updated_at = now()
      WHERE rol = 6 AND event_attendance = 1 AND EXISTS (SELECT 1 FROM checkins WHERE checkins.participant_id = participants.id)
    SQL
    execute <<~SQL.squish
      UPDATE participants
      SET left_company_id = company_id, left_room = NULLIF(btrim(room), ''), company_id = NULL, room = NULL, updated_at = now()
      WHERE rol = 6 AND event_attendance = 1 AND reserved_at IS NULL
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE participants
      SET company_id = COALESCE(company_id, left_company_id), room = COALESCE(room, left_room), updated_at = now()
      WHERE reserved_at IS NULL AND (left_company_id IS NOT NULL OR left_room IS NOT NULL)
    SQL
    remove_column :participants, :left_room
    remove_reference :participants, :left_company, foreign_key: { to_table: :companies }
  end
end
