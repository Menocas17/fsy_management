class AddSuperadminToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :superadmin, :boolean, default: false, null: false
    marked = select_values("UPDATE users SET superadmin = TRUE WHERE participant_id IS NULL RETURNING email_address")
    say "Marcadas como superadmin (revisa que solo esté la cuenta del sistema): #{marked.join(', ').presence || 'ninguna'}"
  end

  def down
    remove_column :users, :superadmin
  end
end
