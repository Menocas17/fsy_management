ActiveSupport::Inflector.inflections(:es) do |inflect|
  inflect.plural(/([aeiouáéíóú])$/i, '\1s')
  inflect.plural(/([^aeiouáéíóús])$/i, '\1es')
  inflect.plural(/z$/i, "ces")
  inflect.irregular "joven", "jóvenes"
end

ActiveSupport::Inflector.inflections(:en) do |inflect|
  inflect.irregular "reserve", "reserves"
end
