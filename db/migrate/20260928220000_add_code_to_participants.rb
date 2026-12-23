class AddCodeToParticipants < ActiveRecord::Migration[8.1]
  def up
    add_column :participants, :code, :string
    add_index :participants, :code, unique: true

    execute <<~SQL.squish
      UPDATE participants SET code = numbered.code
      FROM (
        SELECT id, 'P-' || lpad(row_number() OVER (ORDER BY created_at, id)::text, 4, '0') AS code
        FROM participants
      ) AS numbered
      WHERE participants.id = numbered.id
    SQL
  end

  def down
    remove_index :participants, :code
    remove_column :participants, :code
  end
end
