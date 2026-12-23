class AddMissingColumnsToCheckins < ActiveRecord::Migration[8.1]
  def change
    unless column_exists?(:checkins, :participant_id)
      add_reference :checkins, :participant, type: :uuid, null: false, foreign_key: true, index: { unique: true }
    end
    unless column_exists?(:checkins, :recorded_by_id)
      add_reference :checkins, :recorded_by, type: :uuid, null: true, foreign_key: { to_table: :participants }
    end

    add_column :checkins, :recorded_by_name, :string, null: false unless column_exists?(:checkins, :recorded_by_name)
    add_column :checkins, :recorded_at, :datetime, null: false unless column_exists?(:checkins, :recorded_at)
    add_column :checkins, :source, :integer, null: false, default: 0 unless column_exists?(:checkins, :source)
    add_column :checkins, :client_token, :string unless column_exists?(:checkins, :client_token)

    add_index :checkins, :client_token, unique: true unless index_name_exists?(:checkins, "index_checkins_on_client_token")
    add_index :checkins, :recorded_at unless index_name_exists?(:checkins, "index_checkins_on_recorded_at")
  end
end
