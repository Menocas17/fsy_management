class CreateActivityTasks < ActiveRecord::Migration[8.1]
  def change
    create_table :activity_tasks, id: :uuid do |t|
      t.references :activity, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :text, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    create_table :task_checks, id: :uuid do |t|
      t.references :activity_task, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :company, type: :uuid, foreign_key: { on_delete: :cascade }
      t.references :participant, type: :uuid, foreign_key: { on_delete: :nullify }
      t.boolean :done, null: false, default: false
      t.timestamps
      t.index [ :activity_task_id, :company_id ], unique: true, where: "company_id IS NOT NULL"
      t.index [ :activity_task_id, :participant_id ], unique: true, where: "company_id IS NULL"
    end
  end
end
