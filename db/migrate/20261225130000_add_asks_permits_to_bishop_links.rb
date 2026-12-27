class AddAsksPermitsToBishopLinks < ActiveRecord::Migration[8.1]
  def change
    add_column :bishop_links, :asks_permits, :boolean, default: false, null: false
  end
end
