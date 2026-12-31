class AddAccessGrantsToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :access_grants, :string, array: true, default: [], null: false
    execute <<~SQL.squish
      UPDATE users SET access_grants = array_remove(ARRAY[
        CASE WHEN full_access_granted THEN 'total' END,
        CASE WHEN checkin_access_granted THEN 'registro' END,
        CASE WHEN night_panel_access_granted THEN 'conteo' END
      ]::varchar[], NULL)
      WHERE full_access_granted OR checkin_access_granted OR night_panel_access_granted
    SQL
  end

  def down
    remove_column :users, :access_grants
  end
end
