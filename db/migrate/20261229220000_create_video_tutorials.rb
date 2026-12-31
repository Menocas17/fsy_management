class CreateVideoTutorials < ActiveRecord::Migration[8.1]
  def change
    create_table :video_tutorials, id: :uuid do |t|
      t.string :title, null: false
      t.text :description
      t.integer :category, null: false, default: 0
      t.string :roles, array: true, null: false, default: []
      t.string :permission
      t.integer :duration_seconds
      t.string :uploaded_by_name
      t.timestamps
    end
    add_index :video_tutorials, [ :category, :created_at ]
  end
end
