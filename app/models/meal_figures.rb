class MealFigures
  HEADERS = [ "Día", "Comida", "Hora", "Quiénes comen", "Esperados", "Preparados", "Entregados", "Sobrantes", "Sin explicar", "Estado", "Motivo" ].freeze
  NUMBERS = 4..8

  def initialize(meals = Meal.week)
    @meals = meals
  end

  def rows
    @rows ||= @meals.map do |meal|
      [ meal.activity.day, meal.activity.title, meal.activity.time_range, meal.audience,
        meal.expected, meal.prepared, meal.served, meal.leftover, meal.gap, state(meal), meal.closing_note ]
    end
  end

  # Solo las comidas con todas sus cifras: sumar una a medias descuadraba el total.
  def totals
    complete = rows.select { |row| row[NUMBERS.last] }
    return if complete.empty?

    [ "Total de #{complete.size == 1 ? "1 comida" : "#{complete.size} comidas"} con todas las cifras", nil, nil, nil,
      *NUMBERS.map { |column| complete.sum { |row| row[column] } } ]
  end

  private
    def state(meal)
      return "Cerrada" if meal.closed?
      return "Por comenzar" unless meal.started?

      meal.figures? ? "Por cerrar" : "Faltan cifras"
    end
end
