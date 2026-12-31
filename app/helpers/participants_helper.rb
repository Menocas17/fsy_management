module ParticipantsHelper
  def stake_ward_options
    Participant::WARDS_BY_STAKE.transform_values { |wards| wards.map { |ward| [ Participant.ward_label(ward), ward ] } }
  end

  def active_participant_filters(staff:)
    active = []
    active << { key: "stake", label: (Participant::STAKE_LABELS[params[:stake]] || "Estaca #{params[:stake].to_s.titleize}") } if params[:stake].present?
    active << { key: "ward", label: Participant.ward_label(params[:ward]) } if params[:ward].present?
    active << { key: "gender", label: Participant::GENDER_LABELS[params[:gender]] } if Participant::GENDER_LABELS.key?(params[:gender])
    active << { key: "rol", label: Participant.role_label(params[:rol]) } if staff && params[:rol].present?
    active << { key: "company", label: "Compañía #{params[:company]}" } if params[:company].present?
    care_filters = Participant.care_filters(emotional: can_filter_emotional_information?)
    active << { key: "care", label: care_filters[params[:care]] } if !staff && care_filters.key?(params[:care])
    pending = pending_filters(staff: staff)
    active << { key: "pendiente", label: pending[params[:pendiente]] } if pending.key?(params[:pendiente])
    active << { key: %w[agregados desde], label: added_filter_label } if !staff && added_since_filter
    active
  end

  def added_since_filter
    Participant.added_since_date(params[:agregados], params[:desde])
  end

  def added_on_text(participant)
    "Agregado el #{participant.created_at.strftime('%d/%m/%Y')}"
  end

  def added_filter_label
    case params[:agregados]
    when "hoy" then "Agregados hoy"
    when "fecha" then "Agregados desde el #{added_since_filter.strftime('%d/%m/%Y')}"
    else "Agregados en los últimos #{params[:agregados]} días"
    end
  end

  def pending_filter_options(pending, selected)
    documents, others = pending.partition { |key, _| Participant::DOCUMENT_PENDING_FILTERS.key?(key) }.map { |pairs| pairs.map { |key, label| [ label, key ] } }
    return options_for_select(others, selected) if documents.empty?

    grouped_options_for_select({ "Documentos y permisos" => documents, "Otros pendientes" => others }, selected)
  end

  def medical_note?(value)
    value.to_s.strip.present? && !Participant::MEDICAL_NONE.include?(value.to_s.strip.downcase)
  end

  def critical_medical_labels(*values)
    Participant.critical_medical_labels(*values)
  end

  def tel_href(number)
    digits = number.to_s.gsub(/[^\d+]/, "")
    "tel:#{digits}" if digits.present?
  end

  def company_label_for(participant)
    return unless participant.company

    company_number_hidden?(participant) ? "Ya asignada" : participant.company.name
  end

  def company_number_hidden?(participant = nil)
    return false if participant&.joven? && Current.user&.checkin_member?

    Current.user&.company_hidden? && !practice_mode?
  end
end
