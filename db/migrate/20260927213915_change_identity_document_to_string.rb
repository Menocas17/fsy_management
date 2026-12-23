class ChangeIdentityDocumentToString < ActiveRecord::Migration[8.1]
  def up
    change_column :participants, :identity_document, :string
  end

  def down
    execute "UPDATE participants SET identity_document = NULL WHERE identity_document !~ '^[0-9]{1,9}$'"
    change_column :participants, :identity_document, :integer, using: "identity_document::integer"
  end
end
