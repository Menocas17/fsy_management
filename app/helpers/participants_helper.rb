module ParticipantsHelper
  # Los barrios de cada estaca para el selector: { "bello_horizonte" => [["Barrio Ducuali", "ducuali"], …] }.
  def stake_ward_options
    Participant::WARDS_BY_STAKE.transform_values { |wards| wards.map { |ward| [ Participant.ward_label(ward), ward ] } }
  end

  # Lo mismo que Participant.with_medical_note, para una ficha ya cargada: «Ninguna» no cuenta.
  def medical_note?(value)
    value.to_s.strip.present? && !Participant::MEDICAL_NONE.include?(value.to_s.strip.downcase)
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
