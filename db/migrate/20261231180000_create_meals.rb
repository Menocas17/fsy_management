class CreateMeals < ActiveRecord::Migration[8.1]
  def change
    create_table :meals, id: :uuid do |t|
      t.references :activity, type: :uuid, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.integer :planned
      t.string :planned_note
      t.string :planned_by_name
      t.datetime :planned_at
      t.integer :confirmed_for
      t.string :confirmed_by_name
      t.datetime :confirmed_at
      t.boolean :repeats_open, null: false, default: false
      t.integer :prepared
      t.integer :leftover
      t.integer :served_by_hand
      t.string :closing_note
      t.string :hotel_closed_by_name
      t.datetime :hotel_closed_at
      t.string :food_closed_by_name
      t.datetime :food_closed_at
      t.timestamps
    end

    create_table :meal_servings, id: :uuid do |t|
      t.references :meal, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :participant, type: :uuid, foreign_key: { on_delete: :nullify }
      t.references :recorded_by, type: :uuid, foreign_key: { to_table: :participants, on_delete: :nullify }
      t.string :recorded_by_name, null: false
      t.integer :station, null: false, default: 0
      t.integer :kind, null: false, default: 0
      t.integer :quantity, null: false, default: 1
      t.string :note
      t.boolean :trial, null: false, default: false
      t.string :client_token, null: false, index: { unique: true }
      t.datetime :recorded_at, null: false
      t.timestamps
    end
    add_index :meal_servings, %i[meal_id participant_id station trial], unique: true, where: "kind IN (0, 2)", name: "index_meal_servings_on_first_plate"

    reversible do |dir|
      dir.up { execute "UPDATE logistics_areas SET menu_button = 'comidas' WHERE food AND (menu_button IS NULL OR menu_button = 'dietas')" }
      dir.down { execute "UPDATE logistics_areas SET menu_button = 'dietas' WHERE menu_button = 'comidas'" }
    end
  end
end
