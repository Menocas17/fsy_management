class AddConfirmedAtToAssignments < ActiveRecord::Migration[8.1]
  def change
    add_column :assignments, :confirmed_at, :datetime
  end
end
