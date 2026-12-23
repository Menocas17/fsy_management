class AddScanWindows < ActiveRecord::Migration[8.1]
  def change
    add_column :trainings, :scan_mode, :integer, null: false, default: 0

    create_table :app_settings, id: :uuid do |t|
      t.string :key, null: false
      t.string :value

      t.timestamps
    end
    add_index :app_settings, :key, unique: true
  end
end
