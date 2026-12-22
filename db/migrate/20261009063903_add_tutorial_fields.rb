class AddTutorialFields < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :tutorial_completed_at, :datetime
    add_column :participants, :practice, :boolean, default: false, null: false
    add_index :participants, :practice, where: "practice"
  end
end
