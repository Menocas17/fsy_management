class AddManualPagesToActivities < ActiveRecord::Migration[8.1]
  def change
    add_column :activities, :lideres_manual_page, :integer
    add_column :activities, :joven_manual_page, :integer
  end
end
