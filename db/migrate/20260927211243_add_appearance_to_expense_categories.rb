class AddAppearanceToExpenseCategories < ActiveRecord::Migration[8.1]
  def change
    add_column :expense_categories, :icon, :string, null: false, default: "wallet"
    add_column :expense_categories, :color, :string, null: false, default: "primary"
  end
end
