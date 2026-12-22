class AddRecipientIdsToAlerts < ActiveRecord::Migration[8.1]
  def change
    add_column :alerts, :recipient_ids, :uuid, array: true, null: false, default: []
    add_index :alerts, :recipient_ids, using: :gin
  end
end
