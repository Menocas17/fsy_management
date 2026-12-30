class LoadInfirmaryStock < ActiveRecord::Migration[8.1]
  def up
    say "#{InfirmaryStock.load!} artículos de enfermería"
  end

  def down
  end
end
