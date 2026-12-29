class AddMenuButtonToLogisticsAreas < ActiveRecord::Migration[8.1]
  def up
    add_column :logistics_areas, :menu_button, :string
    { "companias" => %w[%publicidad% %redes%], "videos" => %w[%audiovisual%], "dietas" => %w[%aliment%] }.each do |button, names|
      names.each { |name| execute "UPDATE logistics_areas SET menu_button = '#{button}' WHERE menu_button IS NULL AND name ILIKE '#{name}'" }
    end
  end

  def down
    remove_column :logistics_areas, :menu_button
  end
end
