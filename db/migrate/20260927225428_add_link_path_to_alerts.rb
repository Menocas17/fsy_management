class AddLinkPathToAlerts < ActiveRecord::Migration[8.1]
  def change
    add_column :alerts, :link_path, :string
  end
end
