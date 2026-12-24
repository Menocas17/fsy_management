class CreateSelfRegistrations < ActiveRecord::Migration[8.1]
  def change
    create_table :registration_links, id: :uuid do |t|
      t.string :token, null: false
      t.integer :rol, null: false
      t.references :logistics_area, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :title
      t.date :expires_on, null: false
      t.datetime :revoked_at
      t.string :created_by_name, null: false
      t.timestamps
    end
    add_index :registration_links, :token, unique: true

    create_table :self_registrations, id: :uuid do |t|
      t.references :registration_link, type: :uuid, null: false, foreign_key: true
      t.references :participant, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :full_name, null: false
      t.jsonb :answers, null: false, default: {}
      t.integer :status, null: false, default: 0
      t.string :rejection_reason
      t.string :reviewed_by_name
      t.datetime :reviewed_at
      t.timestamps
    end
    add_index :self_registrations, :status
  end
end
