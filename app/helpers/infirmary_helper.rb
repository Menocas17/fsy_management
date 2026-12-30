module InfirmaryHelper
  REASON_ICONS = { "fiebre" => "thermometer", "malestar" => "activity", "lesion" => "bandage", "alergia" => "shield-plus", "otro" => "stethoscope" }.freeze
  DISPOSITION_STYLES = { "regreso" => [ "undo-2", :green ], "casa" => [ "house", :amber ], "hospital" => [ "ambulance", :rose ] }.freeze

  def infirmary_elapsed(since, now: Time.current)
    minutes = [ ((now - since) / 60).floor, 0 ].max
    return "#{minutes} min" if minutes < 60

    format("%d h %02d", minutes / 60, minutes % 60)
  end

  def infirmary_reason_icon(visit)
    REASON_ICONS.fetch(visit.reason.to_s, "stethoscope")
  end

  def infirmary_disposition_chip(visit)
    icon_name, tone = DISPOSITION_STYLES.fetch(visit.disposition.to_s, [ "check", :neutral ])
    render ChipComponent.new(label: visit.disposition_label || "Alta", tone: tone, icon: icon_name, data: { disposition: visit.disposition })
  end

  def infirmary_person_meta(participant)
    return participant.company&.name || "Sin compañía" if participant.joven?

    [ participant.role_label, company_label_for(participant) ].compact.join(" · ")
  end

  def infirmary_readers(participant)
    participant.joven? ? "enfermería, sus consejeros, su coordinador auxiliar y la dirección" : "enfermería y la dirección"
  end

  def infirmary_notice_reach(people)
    without_account, with_account = people.partition { |person| person.user.nil? }
    on_phone, in_app = with_account.partition { |person| person.user.push_subscriptions.any? }
    { "Se avisó al teléfono de" => on_phone, "Solo lo ven al abrir la app" => in_app, "No les llegó, no tienen cuenta" => without_account }
      .compact_blank.transform_values { |members| members.map(&:full_name).to_sentence(two_words_connector: " y ", last_word_connector: " y ") }
  end

  def infirmary_medical_flags(participant)
    { medical_information: participant.medical_information }.select { |_, value| medical_note?(value) }
  end

  def infirmary_time(time)
    return time.strftime("%H:%M") if time.to_date == Time.zone.today

    "#{SpanishDates.abbr(time.to_date)} #{time.day} · #{time.strftime("%H:%M")}"
  end
end
