class CreateRoomConditions < ActiveRecord::Migration[8.1]
  def change
    create_table :room_conditions, id: :uuid do |t|
      t.integer :number, null: false
      t.integer :kind, null: false, default: 0
      t.integer :strength, null: false, default: 0
      t.boolean :negated, null: false, default: false
      t.boolean :active, null: false, default: true
      t.jsonb :who, null: false, default: []
      t.jsonb :place, null: false, default: []
      t.jsonb :settings, null: false, default: {}
      t.string :created_by_name
      t.timestamps
    end
    add_index :room_conditions, :number, unique: true
  end
end
