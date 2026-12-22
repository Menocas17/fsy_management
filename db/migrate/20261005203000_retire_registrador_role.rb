class RetireRegistradorRole < ActiveRecord::Migration[8.1]
  REGISTRADOR = 4
  LOGISTICA = 5

  def up
    execute "UPDATE participants SET rol = #{LOGISTICA}, logistics_area_id = NULL WHERE rol = #{REGISTRADOR}"
    %w[alerts activities].each do |table|
      execute "UPDATE #{table} SET target_roles = array_remove(target_roles, 'registrador') WHERE 'registrador' = ANY(target_roles)"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
