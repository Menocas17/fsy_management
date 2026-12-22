class CreateAlertDismissals < ActiveRecord::Migration[8.1]
  def change
    create_table :alert_dismissals, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :alert, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false
    end
    add_index :alert_dismissals, [ :user_id, :alert_id ], unique: true

    add_column :users, :alerts_cleared_at, :datetime
  end
end
