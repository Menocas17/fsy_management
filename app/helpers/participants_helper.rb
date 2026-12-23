module ParticipantsHelper
  # Los barrios de cada estaca para el selector: { "bello_horizonte" => [["Barrio Ducuali", "ducuali"], …] }.
  def stake_ward_options
    Participant::WARDS_BY_STAKE.transform_values { |wards| wards.map { |ward| [ Participant.ward_label(ward), ward ] } }
  end

  # Los filtros aplicados a la lista de Jóvenes o de Staff, como { key:, label: }: las fichas que se quitan sobre
  # la tabla (participants/_active_filters) y el subtítulo de la lista impresa (ParticipantListReport). La
  # búsqueda por nombre va aparte: ya se ve en la barra.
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
    active
  end

  # Lo mismo que Participant.with_medical_note, para una ficha ya cargada: «Ninguna» no cuenta.
  def medical_note?(value)
    value.to_s.strip.present? && !Participant::MEDICAL_NONE.include?(value.to_s.strip.downcase)
  end

  # Lo que de verdad pide atención en la ficha médica (y en la dieta: «alérgica al maní»): si todo se marcara en rojo,
  # «Vitaminas diarias» incluido, nadie le haría caso al rojo. Devuelve las etiquetas de lo encontrado, en orden.
  CRITICAL_MEDICAL = {
    "Alergia" => /alerg|anafila|epipen|epinefrina/,
    "Asma" => /asma|inhalador|salbutamol/,
    "Diabetes" => /diabet|insulina|glucosa|glucemia/,
    "Epilepsia" => /epilep|convulsi/,
    "Corazón" => /cardi|corazon|marcapaso|arritmia/,
    "Sangrado" => /hemofil|anticoagul/
  }.freeze

  def critical_medical_labels(*values)
    text = I18n.transliterate(values.select { |value| medical_note?(value) }.join(" ").downcase)
    CRITICAL_MEDICAL.select { |_, pattern| text.match?(pattern) }.keys
  end

  # Solo dígitos y el «+» inicial: lo que el teléfono necesita para marcar.
  def tel_href(number)
    digits = number.to_s.gsub(/[^\d+]/, "")
    "tel:#{digits}" if digits.present?
  end

  # La compañía de una ficha como la puede leer quien mira: con las compañías cerradas (User#company_hidden?), el
  # staff sin acceso total sabe que ya tiene una, pero no cuál (ni su número). nil si no tiene compañía.
  def company_label_for(participant)
    return unless participant.company

    company_number_hidden? ? "Ya asignada" : participant.company.name
  end

  def company_number_hidden?
    Current.user&.company_hidden? && !practice_mode?
  end
end
