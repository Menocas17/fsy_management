class RemoveCoordinatorsFromAuxiliarCompanies < ActiveRecord::Migration[8.1]
  def change
    remove_reference :auxiliar_companies, :coordinator, type: :uuid, index: true,
                     foreign_key: { to_table: :participants, on_delete: :nullify }
    remove_reference :auxiliar_companies, :second_coordinator, type: :uuid, index: true,
                     foreign_key: { to_table: :participants, on_delete: :nullify }
  end
end
