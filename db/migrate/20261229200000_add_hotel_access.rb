class AddHotelAccess < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :hotel_notes, :text
    add_column :users, :hotel_name, :string
  end
end
