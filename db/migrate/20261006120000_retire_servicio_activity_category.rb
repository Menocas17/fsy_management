class RetireServicioActivityCategory < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE activities SET category = 3 WHERE category = 4"
  end

  def down
  end
end
