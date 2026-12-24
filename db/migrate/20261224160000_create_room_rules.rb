class CreateRoomRules < ActiveRecord::Migration[8.1]
  def change
    create_table :room_rules, id: :uuid do |t|
      t.references :participant, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :other, type: :uuid, null: false, foreign_key: { to_table: :participants, on_delete: :cascade }
      t.integer :number, null: false
      t.integer :kind, null: false
      t.string :note
      t.string :created_by_name
      t.timestamps
    end
    add_index :room_rules, [ :participant_id, :other_id, :kind ], unique: true
    add_index :room_rules, :number, unique: true
  end
end
