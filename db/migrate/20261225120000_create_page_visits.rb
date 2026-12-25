class CreatePageVisits < ActiveRecord::Migration[8.1]
  def change
    create_table :page_visits do |t|
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :actor_name, null: false
      t.uuid :participant_id
      t.string :title
      t.string :path, null: false
      t.string :ip_address
      t.string :user_agent
      t.datetime :created_at, null: false
    end
    add_index :page_visits, :created_at
    add_index :page_visits, [ :participant_id, :created_at ]
    add_index :page_visits, [ :user_id, :created_at ], name: "index_page_visits_on_user_and_time"
  end
end
