class CreateActivityLeads < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :company_lead, :integer, null: false, default: 0

    create_table :activity_leads, id: :uuid do |t|
      t.references :activity, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :company, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :participant, type: :uuid, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index [ :activity_id, :company_id ], unique: true
    end

    reversible do |dir|
      dir.up do
        Activity.reset_column_information
        say "#{EventAgenda.load_company_leads} actividades que cada compañía se reparte"
      end
    end
  end
end
