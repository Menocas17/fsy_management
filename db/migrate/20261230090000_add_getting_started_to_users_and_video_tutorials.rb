class AddGettingStartedToUsersAndVideoTutorials < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :app_installed_at, :datetime
    add_column :users, :video_tutorial_seen_at, :datetime
    add_column :users, :getting_started_hidden_at, :datetime
    add_column :video_tutorials, :install_platform, :string
    add_index :video_tutorials, :install_platform, unique: true
  end
end
