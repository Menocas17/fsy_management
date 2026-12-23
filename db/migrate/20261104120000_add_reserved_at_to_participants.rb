class AddReservedAtToParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :participants, :reserved_at, :datetime
    add_index :participants, :reserved_at, where: "reserved_at IS NOT NULL"
  end
end
