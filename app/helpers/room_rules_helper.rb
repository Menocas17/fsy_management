module RoomRulesHelper
  RULE_STATUS = {
    cumple: [ "Se cumple ahora", :green ],
    no_cumple: [ "No se cumple ahora", :rose ],
    sin_cuarto: [ "Falta cuarto", :neutral ]
  }.freeze

  def room_rule_person_detail(person)
    [ Participant.role_label(person.rol), Participant::GENDER_LABELS[person.gender], ("Cuarto #{person.room}" if person.room.present?) ].compact.join(" · ")
  end

  def room_rule_status_chip(rule)
    label, tone = RULE_STATUS.fetch(rule.status)
    render ChipComponent.new(label: label, tone: tone, data: { rule_status: rule.status })
  end
end
