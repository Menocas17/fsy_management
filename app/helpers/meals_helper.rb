module MealsHelper
  def meal_state_chip(meal)
    label, tone, icon_name = if meal.closed? then [ "Cerrada", :neutral, "lock" ]
    elsif meal.outdated? then [ "Revisar", :amber, "triangle-alert" ]
    elsif meal.confirmed? then [ "Confirmado", :green, "circle-check-big" ]
    else [ "Por confirmar", :amber, nil ]
    end
    render ChipComponent.new(label: label, tone: tone, icon: icon_name, data: { meal_state: label.parameterize })
  end

  def plates(count) = pluralize(count, "plato", plural: "platos")

  def meal_diets_label(count)
    count.zero? ? "Sin dietas especiales" : pluralize(count, "dieta especial", plural: "dietas especiales")
  end

  def meal_balance(meal)
    return "faltan cifras" unless meal.figures?

    gap = meal.gap
    result = if gap.zero? then "cuadra"
    elsif gap.positive? then "#{plates(gap)} sin explicar"
    else "#{plates(-gap)} de más"
    end
    "#{meal.prepared} preparados, #{meal.served} entregados, #{meal.leftover} sobrantes: #{result}"
  end

  def meal_gap(meal)
    gap = meal.gap
    if gap.nil? then [ :neutral, "circle-help", "Todavía faltan cifras para comparar." ]
    elsif gap.zero? then [ :green, "circle-check-big", "Cuadra: preparados menos entregados da los sobrantes." ]
    elsif gap.positive? then [ :rose, "triangle-alert", "No cuadra: #{gap == 1 ? "hay 1 plato" : "hay #{gap} platos"} sin explicar." ]
    else [ :rose, "triangle-alert", "No cuadra: #{gap == -1 ? "sobra 1 plato" : "sobran #{-gap} platos"} de más." ]
    end
  end

  def scannable?(meal)
    MealScanning.enabled? && meal.open? && !Current.viewing_as?
  end

  def meal_number_field(name, value, label:, id: name)
    number_field_tag name, value, id: id, min: 0, max: Meal::MAX_PLATES, step: 1, inputmode: "numeric", autocomplete: "off",
                     aria: { label: label }, class: "#{field_input_classes} tabular-nums"
  end
end
