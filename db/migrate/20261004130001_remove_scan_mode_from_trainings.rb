class RemoveScanModeFromTrainings < ActiveRecord::Migration[8.1]
  def change
    remove_column :trainings, :scan_mode, :integer, default: 0, null: false
  end
end
