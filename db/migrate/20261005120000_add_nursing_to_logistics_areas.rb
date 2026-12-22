class AddNursingToLogisticsAreas < ActiveRecord::Migration[8.1]
  def change
    add_column :logistics_areas, :nursing, :boolean, null: false, default: false
  end
end
