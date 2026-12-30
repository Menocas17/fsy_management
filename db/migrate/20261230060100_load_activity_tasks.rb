class LoadActivityTasks < ActiveRecord::Migration[8.1]
  def up
    say "#{EventAgenda.load_preparation} actividades con su lista de preparación"
  end

  def down
  end
end
