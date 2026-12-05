class AddThemeToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :theme, :string
    add_column :users, :theme_greeted_at, :datetime
  end
end
