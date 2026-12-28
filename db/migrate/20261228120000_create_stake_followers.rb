class CreateStakeFollowers < ActiveRecord::Migration[8.1]
  def change
    create_table :stake_followers, id: :uuid do |t|
      t.references :participant, type: :uuid, null: false, foreign_key: true
      t.integer :stake, null: false
      t.timestamps
    end
    add_index :stake_followers, %i[participant_id stake], unique: true
    add_index :stake_followers, :stake
  end
end
