class CreateActivityNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :activity_notes, id: :uuid do |t|
      t.references :activity, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :participant, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.text :body, null: false, default: ""
      t.timestamps
      t.index [ :activity_id, :participant_id ], unique: true
    end
  end
end
