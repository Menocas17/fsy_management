class CreateVideos < ActiveRecord::Migration[8.1]
  def change
    create_table :videos, id: :uuid do |t|
      t.string :title, null: false
      t.text :description
      t.integer :audience, null: false, default: 0
      t.integer :duration_seconds
      t.string :uploaded_by_name
      t.timestamps
    end
    add_index :videos, :created_at
  end
end
