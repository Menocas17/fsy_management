class ConnectInventoriesToInfirmary < ActiveRecord::Migration[8.1]
  def change
    add_column :inventories, :infirmary, :boolean, null: false, default: false
    add_reference :inventory_movements, :infirmary_note, type: :uuid, foreign_key: { on_delete: :nullify }
  end
end
