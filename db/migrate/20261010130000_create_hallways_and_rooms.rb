class CreateHallwaysAndRooms < ActiveRecord::Migration[8.1]
  def change
    create_table :hallways, id: :uuid do |t|
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.integer :gender
      t.boolean :long, null: false, default: false
      t.timestamps
    end
    add_index :hallways, :name, unique: true

    create_table :rooms, id: :uuid do |t|
      t.references :hallway, type: :uuid, null: false, foreign_key: true
      t.string :number, null: false
      t.integer :position, null: false, default: 0
      t.integer :capacity, null: false, default: 4
      t.integer :purpose, null: false, default: 0
      t.timestamps
    end
    add_index :rooms, :number, unique: true
  end
end
