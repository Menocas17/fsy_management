class AddNightPanelAccessGrantedToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :night_panel_access_granted, :boolean, default: false, null: false
  end
end
