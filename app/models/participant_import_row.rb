class ParticipantImportRow < ApplicationRecord
  belongs_to :participant_import
  belongs_to :participant, optional: true

  enum :status, { imported: 0, pending: 1, approved: 2, discarded: 3, assigned: 4 }

  STATUS_LABELS = { "imported" => "Entró", "pending" => "Por resolver", "approved" => "Aprobada", "discarded" => "Descartada",
                    "assigned" => "Ya estaba" }.freeze

  EDITABLE = {
    first_name: "Nombres", last_name: "Apellidos", preferred_name: "Nombre que se prefiere",
    birth_date: "Fecha de nacimiento", date_of_inscription: "Fecha de inscripción", registration_status: "Estado de inscripción", age: "Edad", gender: "Sexo", stake: "Estaca / Distrito", ward: "Barrio / Rama",
    shirt_number: "Talla", rol: "Rol", identity_document: "Cédula", company_number: "Compañía",
    auxiliar_company: "Compañía auxiliar", logistics_area: "Área de logística", room: "Cuarto", phone_number: "Teléfono", email_address: "Correo",
    emergency_contact_name: "Contacto de emergencia", emergency_contact_number: "Teléfono de emergencia",
    emergency_contact_relation: "Parentesco", emergency_contact_email: "Correo de emergencia",
    emergency_contact_2_name: "Segundo contacto", emergency_contact_2_number: "Teléfono del segundo contacto",
    emergency_contact_2_email: "Correo del segundo contacto", bishop_name: "Obispo", bishop_email: "Correo del obispo",
    medical_information: "Información médica", allergies: "Alergias", medicines: "Medicinas", diet: "Dieta",
    additional_instructions: "Notas"
  }.freeze

  def evaluator
    ImportRowEvaluator.new(values)
  end

  def name
    [ values["first_name"], values["last_name"] ].compact_blank.join(" ").presence || "sin nombre"
  end

  def blocking?
    issues.any? { |issue| issue["blocking"] }
  end

  def status_label
    STATUS_LABELS.fetch(status, status)
  end

  def matches
    ids = issues.filter_map { |issue| issue["match_id"] }.uniq
    Participant.where(id: ids).index_by(&:id)
  end

  def reevaluate!
    update!(issues: evaluator.evaluate.issues)
  end

  def approve!(by_name)
    evaluation = evaluator
    participant = evaluation.apply!
    unless participant
      update!(issues: evaluation.issues)
      return false
    end

    update!(status: :approved, participant: participant, issues: evaluation.issues,
            resolved_by_name: by_name, resolved_at: Time.current)
  end

  def company
    number = values["company_number"].to_s[/\d+/]
    Company.find_by(number: number.to_i) if number
  end

  def assign_to!(participant, by_name)
    target = company
    errors.add(:base, "#{participant.full_name} no es un joven") unless participant.joven?
    errors.add(:base, "la compañía «#{values["company_number"]}» no existe") unless target
    return false if errors.any?

    transaction do
      previous = participant.company
      participant.update!(company: target)
      note = if participant.not_coming? then "No asistirá: se guardó la #{target.name} por si al final viene"
      elsif previous && previous != target then "Pasó de la #{previous.name} a la #{target.name}"
      else "Quedó en la #{target.name}"
      end
      update!(status: :assigned, participant: participant, resolved_by_name: by_name, resolved_at: Time.current,
              issues: [ { "text" => "#{note} (era la misma persona)", "blocking" => false, "match_id" => nil } ])
    end
  rescue ActiveRecord::RecordInvalid => error
    errors.add(:base, error.record.errors.full_messages.to_sentence)
    false
  end

  def discard!(by_name)
    update!(status: :discarded, resolved_by_name: by_name, resolved_at: Time.current)
  end
end
