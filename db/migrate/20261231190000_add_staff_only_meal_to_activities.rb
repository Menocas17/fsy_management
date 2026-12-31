class AddStaffOnlyMealToActivities < ActiveRecord::Migration[8.1]
  def up
    add_column :activities, :staff_only_meal, :boolean, null: false, default: false

    arrival = Rails.configuration.x.event_start_on.in_time_zone
    departure = Rails.configuration.x.agenda_end_on.in_time_zone
    mark_staff_only arrival, arrival.change(hour: 7, min: 59)
    mark_staff_only departure.change(hour: 11), departure.end_of_day
  end

  def down
    remove_column :activities, :staff_only_meal
  end

  private
    def mark_staff_only(from, to)
      execute <<~SQL.squish
        UPDATE activities SET staff_only_meal = TRUE
        WHERE category = 1 AND starts_at BETWEEN #{quote(from.utc.to_fs(:db))} AND #{quote(to.utc.to_fs(:db))}
      SQL
    end
end
