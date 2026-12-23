class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Los ids son UUID: sin esto .first y .last devuelven cualquier registro.
  self.implicit_order_column = [ "created_at", "id" ]
end
