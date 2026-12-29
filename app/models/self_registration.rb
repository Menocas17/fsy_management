class SelfRegistration < ApplicationRecord
  FIELDS = %w[first_name last_name preferred_name gender birth_date identity_document stake ward other_stake other_ward
              phone_number email_address emergency_contact_name emergency_contact_relation emergency_contact_number
              emergency_contact_email emergency_contact_2_name emergency_contact_2_relation emergency_contact_2_number
              emergency_contact_2_email bishop_name bishop_email shirt_number medical_information diet emotional_information].freeze
  REQUIRED = { "birth_date" => "la fecha de nacimiento", "emergency_contact_name" => "el nombre del contacto de emergencia",
               "emergency_contact_number" => "el número del contacto de emergencia" }.freeze
  STAFF_REQUIRED = { "phone_number" => "tu teléfono", "email_address" => "tu correo" }.freeze
  IMAGE_TYPES = DocumentSubmission::IMAGE_TYPES
  MAX_BYTES = DocumentSubmission::MAX_BYTES

  belongs_to :registration_link
  belongs_to :participant, optional: true
  has_one_attached :photo

  enum :status, { pending: 0, approved: 1, rejected: 2 }
  STATUS_LABELS = { "pending" => "Por revisar", "approved" => "Aprobado", "rejected" => "Descartado" }.freeze

  before_validation -> { self.full_name = [ answers["first_name"], answers["last_name"] ].compact_blank.join(" ").squish }
  validates :full_name, presence: true
  validate :photo_is_an_image
  validate :answers_make_a_ficha, on: :create

  def self.document_types_for(link)
    link.for_joven? ? %w[partida cedula pasaporte] : %w[cedula pasaporte]
  end

  def self.from_form(link, values)
    values = values.to_h
    registration = new(registration_link: link, answers: values.slice(*FIELDS).transform_values { |value| value.to_s.strip }.compact_blank)
    participant = registration.to_participant
    registration.answers["birth_date"] = participant.birth_date.iso8601 if participant.birth_date
    type = values["document_type"].presence_in(document_types_for(link))
    number = IdentityDocument.normalize(type, values["identity_document"])
    registration.answers["document_type"] = type if type
    registration.answers.delete("identity_document")
    registration.answers["identity_document"] = number if number
    registration
  end

  def document_type_label
    IdentityDocument::TYPES[answers["document_type"]]
  end

  def to_participant
    Participant.new(answers.slice(*FIELDS)).tap do |participant|
      participant.rol = registration_link.rol
      participant.logistics_area_id = registration_link.logistics_area_id
    end
  end

  def status_label
    STATUS_LABELS.fetch(status)
  end

  def possible_matches
    @possible_matches ||= begin
      same_role = { rol: Participant.rols[registration_link.rol] }
      match = JovenMatcher.new(Participant.where(same_role).to_a + Participant.in_reserve.where(same_role).to_a)
                          .match(first_name: answers["first_name"], last_name: answers["last_name"],
                                 birth_date: answers["birth_date"].presence&.to_date, identity_document: answers["identity_document"])
      match.candidates.map { |candidate| [ candidate, match.reason ] }
    end
  end

  private
    def photo_is_an_image
      if !photo.attached?
        errors.add(:photo, "es obligatoria") if new_record?
      elsif IMAGE_TYPES.exclude?(photo.blob.content_type)
        errors.add(:photo, "tiene que ser una imagen (JPG, PNG o HEIC)")
      elsif photo.blob.byte_size > MAX_BYTES
        errors.add(:photo, "pesa demasiado: hasta #{MAX_BYTES / 1.megabyte} MB")
      end
    end

    def document_problem(birth_date)
      return if answers["identity_document"].blank?
      return "Elige qué documento es: #{self.class.document_types_for(registration_link).map { |type| IdentityDocument::TYPES[type].downcase }.to_sentence(two_words_connector: " o ", last_word_connector: " o ")}." if answers["document_type"].blank?

      error = IdentityDocument.error_for(answers["document_type"], answers["identity_document"], birth_date: birth_date)
      "El número del documento #{error}." if error
    end

    def answers_make_a_ficha
      required = registration_link.staff? ? REQUIRED.merge(STAFF_REQUIRED) : REQUIRED
      required.each { |key, label| errors.add(:base, "Falta #{label}.") if answers[key].blank? }

      participant = to_participant
      document_problem(participant.birth_date)&.then { |problem| errors.add(:base, problem) }
      participant.valid?
      participant.errors.each do |error|
        next if error.attribute == :birth_date && answers["birth_date"].blank?
        next if error.attribute == :identity_document

        errors.add(:base, error.full_message)
      end
    end
end
