class DocumentSubmission < ApplicationRecord
  belongs_to :bishop_link
  belongs_to :participant, optional: true

  enum :document_type, { cedula: 0, pasaporte: 1, partida: 2 }, validate: { allow_nil: true }
  enum :status, { pending: 0, approved: 1, discarded: 2 }

  DOCUMENT_TYPE_LABELS = IdentityDocument::TYPES
  REPLACED_BY = "el obispo, que mandó otro más nuevo".freeze
  STATUS_LABELS = { "pending" => "Por revisar", "approved" => "Aprobado", "discarded" => "Descartado" }.freeze

  IMAGE_TYPES = %w[image/jpeg image/png image/webp image/heic image/heif].freeze
  MAX_BYTES = 15.megabytes

  has_one_attached :document_photo
  has_one_attached :portrait
  has_one_attached :registration_form
  has_one_attached :authorization

  before_validation :normalize_document_number

  validates :document_type, presence: true, if: :includes_document?
  validates :document_number, presence: { message: "es obligatorio" }, if: :includes_document?
  validate -> { (error = IdentityDocument.error_for(document_type, document_number)) && errors.add(:document_number, error) },
           if: -> { includes_document? && document_number.present? }
  validates :document_number, length: { maximum: 80 }
  validates :typed_name, length: { maximum: 120 }
  validate :someone_chosen
  validate :document_photo_present, on: :create, if: :includes_document?
  validate :portrait_present, on: :create, if: -> { !includes_document? && bishop_link&.asks_portrait? && !permits_attached? }
  validate :something_sent, on: :create
  validate :images_ok
  validate :permits_ok

  scope :outside_reserve, -> { where(participant_id: nil).or(where(participant_id: Participant.select(:id))) }
  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def document_type_label
    return DOCUMENT_TYPE_LABELS.fetch(document_type.to_s, document_type.to_s) if includes_document?

    portrait.attached? ? "Solo foto" : "Permisos firmados"
  end

  def permit_attachments
    SignedPermits::KINDS.keys.to_h { |kind| [ kind, public_send(kind) ] }.select { |_, attachment| attachment.attached? }
  end

  def permits_attached?
    permit_attachments.any?
  end

  def identity?
    includes_document? || portrait.attached?
  end

  def parts
    parts = permit_attachments.keys
    identity? ? parts + [ "identity" ] : parts
  end

  def status_label
    STATUS_LABELS.fetch(status, status)
  end

  def name
    participant&.full_name || typed_name.presence || "Sin nombre"
  end

  def formatted_document_number
    cedula? && document_number.to_s.match?(/\A\d{13}[A-Z]\z/) ? "#{document_number[0, 3]}-#{document_number[3, 6]}-#{document_number[9, 5]}" : document_number
  end

  def issues
    list = []
    unless participant
      list << { text: "Elige a qué joven corresponde: el obispo no lo encontró en la lista.", blocking: true }
      return list
    end

    if includes_document? && (other = holder_of_number)
      list << { text: "Ese número ya está en la ficha de #{other.full_name}.", blocking: true, match: other }
    end

    current = participant.identity_document
    if includes_document? && current.present?
      list << if current == number_for_ficha
        { text: "Su ficha ya tiene este mismo número.", blocking: false }
      else
        { text: "Su ficha tiene otro número (#{participant.formatted_identity_document}): se reemplaza.", blocking: false }
      end
    end

    if includes_document? && cedula? && (born = cedula_birth_date) && participant.birth_date && born != participant.birth_date
      list << { text: "La cédula dice que nació el #{born.strftime("%d/%m/%Y")}, y su ficha, el #{participant.birth_date.strftime("%d/%m/%Y")}.", blocking: false }
    end

    if portrait.attached? && participant.avatar.attached?
      text = includes_document? ? "Ya tiene foto en su ficha: la nueva la reemplaza solo si lo marcas." : "Ya tiene foto en su ficha: al aprobar, la nueva la reemplaza."
      list << { text: text, blocking: false }
    end

    permit_attachments.each_key do |kind|
      if participant.public_send(SignedPermits::KINDS.fetch(kind)[:ficha]).attached?
        list << { text: "Ya tiene #{SignedPermits.label(kind).downcase} en su ficha: el nuevo lo reemplaza.", blocking: false }
      end
    end

    others = DocumentSubmission.pending.where(participant: participant).where.not(id: id).count
    list << { text: "Hay #{others == 1 ? "otro envío" : "#{others} envíos más"} por revisar para este joven.", blocking: false } if others.positive?
    list
  end

  def blocking?
    issues.any? { |issue| issue[:blocking] }
  end

  def approve!(by_name:, use_portrait:)
    if (blocking = issues.find { |issue| issue[:blocking] })
      errors.add(:base, blocking[:text])
      return false
    end

    transaction do
      if includes_document?
        participant.identity_document = number_for_ficha
        participant.identity_document_photo.attach(document_photo.blob)
      end
      participant.avatar.attach(portrait.blob) if use_portrait && portrait.attached?
      permit_attachments.each { |kind, attachment| participant.public_send(SignedPermits::KINDS.fetch(kind)[:ficha]).attach(attachment.blob) }
      participant.save!(validate: false)
      update!(status: :approved, reviewed_by_name: by_name, reviewed_at: Time.current)
    end
    true
  end

  def discard!(by_name:)
    update!(status: :discarded, reviewed_by_name: by_name, reviewed_at: Time.current)
  end

  def number_for_ficha
    return unless includes_document?

    document_number.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence
  end

  def cedula_birth_date
    IdentityDocument.cedula_birth_date(document_number)
  end

  private
    def holder_of_number
      number = number_for_ficha
      Participant.where(identity_document: number).where.not(id: participant_id).first if number
    end

    def normalize_document_number
      self.document_type = self.document_number = nil unless includes_document?
      self.document_number = IdentityDocument.normalize(document_type, document_number)
      self.typed_name = typed_name.to_s.squish.presence
    end

    def someone_chosen
      return if participant_id.present? || typed_name.present?

      errors.add(:base, "Elige al joven de la lista o, si no aparece, escribe su nombre completo.")
    end

    def document_photo_present
      errors.add(:document_photo, "es obligatoria") unless document_photo.attached?
    end

    def portrait_present
      errors.add(:portrait, "es obligatoria") unless portrait.attached?
    end

    def something_sent
      return if document_photo.attached? || portrait.attached? || permits_attached?

      errors.add(:base, "Sube al menos una foto o un permiso firmado.")
    end

    def permits_ok
      permit_attachments.each do |kind, attachment|
        error = SignedPermits.file_error(attachment.blob, attachment.blob.content_type)
        errors.add(kind.to_sym, error) if error
      end
    end

    def images_ok
      { document_photo: document_photo, portrait: portrait }.each do |field, attachment|
        next unless attachment.attached?

        blob = attachment.blob
        errors.add(field, "tiene que ser una imagen (JPG, PNG o HEIC)") unless IMAGE_TYPES.include?(blob.content_type)
        errors.add(field, "pesa demasiado: hasta #{MAX_BYTES / 1.megabyte} MB") if blob.byte_size > MAX_BYTES
      end
    end
end
