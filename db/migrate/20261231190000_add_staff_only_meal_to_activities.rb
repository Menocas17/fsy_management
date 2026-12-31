class AddStaffOnlyMealToActivities < ActiveRecord::Migration[8.1]
  def up
    add_column :activities, :staff_only_meal, :boolean, null: false, default: false

    departure = Rails.configuration.x.agenda_end_on
    execute <<~SQL.squish
      UPDATE activities SET staff_only_meal = TRUE
      WHERE category = 1 AND starts_at BETWEEN #{quote(departure.in_time_zone.change(hour: 11).utc.to_fs(:db))} AND #{quote(departure.end_of_day.utc.to_fs(:db))}
    SQL
  end

  def down
    remove_column :activities, :staff_only_meal
  end
end
