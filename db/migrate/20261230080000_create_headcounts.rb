class CreateHeadcounts < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :headcount, :boolean, null: false, default: false

    create_table :headcounts, id: :uuid do |t|
      t.references :activity, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :company, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.uuid :missing_ids, array: true, null: false, default: []
      t.string :taken_by_name, null: false
      t.datetime :taken_at, null: false
      t.timestamps
      t.index [ :activity_id, :company_id ], unique: true
    end

    reversible do |dir|
      dir.up do
        Activity.reset_column_information
        say "#{EventAgenda.load_headcounts} actividades con recuento"
      end
    end
  end
end
