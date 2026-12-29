class CreateBedHolds < ActiveRecord::Migration[8.1]
  def change
    create_table :bed_holds, id: :uuid do |t|
      t.references :room, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :note
      t.integer :gender
      t.timestamps
    end
  end
end
