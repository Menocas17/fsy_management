class CreateCheckins < ActiveRecord::Migration[8.1]
  def change
    create_table :checkins, id: :uuid do |t|
      t.references :participant, type: :uuid, null: false, foreign_key: true
      t.references :recorded_by, type: :uuid, null: true, foreign_key: { to_table: :participants }
      t.string :recorded_by_name, null: false
      t.datetime :recorded_at, null: false
      t.integer :source, null: false, default: 0
      t.string :client_token

      t.timestamps
    end

    add_index :checkins, :participant_id, unique: true
    add_index :checkins, :client_token, unique: true
    add_index :checkins, :recorded_at
  end
end
