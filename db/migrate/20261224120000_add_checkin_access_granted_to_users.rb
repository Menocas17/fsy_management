class AddCheckinAccessGrantedToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :checkin_access_granted, :boolean, default: false, null: false
  end
end
