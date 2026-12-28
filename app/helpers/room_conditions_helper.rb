module RoomConditionsHelper
  def room_condition_choice_sets
    @room_condition_choice_sets ||= (RoomCondition::PERSON_FIELDS.values + RoomCondition::PLACE_FIELDS.values)
      .select { |field| field.type == :choice }.to_h { |field| [ field.key, RoomCondition.choices(field.key) ] }
  end

  def room_condition_result_chip(result, current: false)
    label, tone = if result.nil? then [ "En pausa", :neutral ]
    elsif result.skipped? then [ current ? "Hoy no aplica a nadie con cuarto" : "No aplica a nadie", :neutral ]
    elsif result.met? then [ "#{current ? "Hoy: " : ""}cumplen #{result.applicable == 1 ? "1 de 1" : "los #{result.applicable}"}", :green ]
    else [ "#{current ? "Hoy: " : ""}cumplen #{result.complying} de #{result.applicable}", :amber ]
    end
    render ChipComponent.new(label: label, tone: tone, data: { condition_status: result.nil? ? "pausa" : (result.skipped? ? "no_aplica" : (result.met? ? "cumple" : "no_cumple")) })
  end

  def room_condition_field_options(fields, selected)
    options = fields.values.map do |field|
      [ field.label, field.key, { data: { type: field.type, op_labels: field.op_labels.to_json } } ]
    end
    options_for_select(options, selected)
  end

  def room_condition_op_options(field, selected_op)
    safe_join(RoomCondition::OPS.flat_map do |type, ops|
      ops.map do |op, label|
        own = field.type == type
        tag.option((own && field.op_labels[op]) || label, value: op, selected: own && op == selected_op,
                   hidden: !own, disabled: !own, data: { type: type, label: label })
      end
    end)
  end
end
