class AddCheckinToLogisticsAreas < ActiveRecord::Migration[8.1]
  def up
    return if column_exists?(:logistics_areas, :checkin)

    add_column :logistics_areas, :checkin, :boolean, null: false, default: false
    execute "UPDATE logistics_areas SET checkin = TRUE WHERE name = 'Registro'"
  end

  def down
    remove_column :logistics_areas, :checkin if column_exists?(:logistics_areas, :checkin)
  end
end
