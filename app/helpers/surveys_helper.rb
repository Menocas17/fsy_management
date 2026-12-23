module SurveysHelper
  STATUS_TONES = { "borrador" => :neutral, "abierta" => :green, "cerrada" => :amber }.freeze

  def survey_status_chip(survey)
    render ChipComponent.new(label: survey.status_label, tone: STATUS_TONES.fetch(survey.effective_status),
                             data: { survey_status: survey.effective_status })
  end

  def survey_field_type_label(type)
    Survey::FIELD_TYPES.dig(type, :label) || type
  end

  def survey_field_type_icon(type)
    Survey::FIELD_TYPES.dig(type, :icon) || "circle-question-mark"
  end

  # «Cierra el 24/12» o «Cerró el …», para las tarjetas.
  def survey_deadline_line(survey)
    return unless survey.closes_on

    survey.closes_on < Date.current ? "Cerró el #{survey.closes_on.strftime('%d/%m/%Y')}" : "Hasta el #{survey.closes_on.strftime('%d/%m/%Y')}"
  end
end
