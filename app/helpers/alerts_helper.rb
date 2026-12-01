module AlertsHelper
  # A dónde lleva tocar una alerta: el enlace que trae (finanzas), lo que anuncia (la actividad en la agenda,
  # la asignación en tu perfil) o, si no apunta a nada, la alerta misma.
  def alert_destination_path(alert)
    return alert.link_path if alert.link_path.to_s.match?(%r{\A/(?![/\\])})
    return myprofile_participants_path if alert.source_asignacion?
    return agenda_path(date: alert.activity.day, activity_id: alert.activity.id) if alert.activity

    alert_path(alert)
  end

  # A quiénes se puede mandar una alerta «a personas»: todo el staff, y los jóvenes solo cuando dirección ya
  # los abrió para quien envía (CompanyReveal). Lo mismo valida el controlador al recibir los ids.
  def alert_recipient_scope
    scope = Participant.all
    Current.user&.jovenes_hidden? ? scope.staff : scope
  end

  # Las opciones del buscador: el staff primero, luego los jóvenes, cada uno con lo que ayuda a distinguir a
  # dos con el mismo nombre (el rol, y en un joven su barrio).
  def alert_recipient_options
    alert_recipient_scope.select(:id, :first_name, :last_name, :rol, :ward, :other_ward)
                         .sort_by { |person| [ person.joven? ? 1 : 0, person.full_name.downcase ] }
                         .map { |person| [ person, alert_recipient_detail(person) ] }
  end

  def alert_recipient_detail(person)
    [ Participant.role_label(person.rol), (person.ward_name.presence if person.joven?) ].compact.join(" · ")
  end

  def alerts_total_label(count)
    count.positive? ? pluralize(count, "alerta", plural: "alertas") : "Sin alertas por ahora"
  end
end
