class CreateSurveys < ActiveRecord::Migration[8.1]
  def change
    create_table :surveys, id: :uuid do |t|
      t.string :title, null: false
      t.text :description
      # Los campos van en jsonb: cada encuesta pide cosas distintas. Ver Survey::FIELD_TYPES.
      t.jsonb :fields, null: false, default: []
      t.integer :audience, null: false, default: 0
      t.string :target_roles, array: true, null: false, default: []
      t.integer :status, null: false, default: 0
      t.date :closes_on
      t.references :created_by, type: :uuid, foreign_key: { to_table: :participants, on_delete: :nullify }
      t.string :created_by_name
      t.datetime :published_at
      t.datetime :closed_at
      t.timestamps
    end
    add_index :surveys, :status

    create_table :survey_responses, id: :uuid do |t|
      t.references :survey, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :participant, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.jsonb :answers, null: false, default: {}
      t.timestamps
    end
    add_index :survey_responses, %i[survey_id participant_id], unique: true
  end
end
