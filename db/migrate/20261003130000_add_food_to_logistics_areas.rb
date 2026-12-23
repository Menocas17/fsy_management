class AddFoodToLogisticsAreas < ActiveRecord::Migration[8.1]
  def change
    add_column :logistics_areas, :food, :boolean, null: false, default: false
  end
end
