# Lo que un obispo manda por su enlace (BishopLink): el número de identificación de un joven, la foto del
# documento y, si la tiene, una foto del joven. Queda en espera, fuera de la ficha, hasta que alguien con acceso
# total lo revisa (DocumentSubmissionsController): al aprobarlo el número pasa a la ficha y el retrato a su foto.
# La foto del documento se queda aquí, como respaldo para el revisor: nunca se muestra en la ficha.
class DocumentSubmission < ApplicationRecord
  belongs_to :bishop_link
  belongs_to :participant, optional: true

  enum :document_type, { cedula: 0, pasaporte: 1, partida: 2 }, validate: { allow_nil: true }
  enum :status, { pending: 0, approved: 1, discarded: 2 }

  DOCUMENT_TYPE_LABELS = { "cedula" => "Cédula", "pasaporte" => "Pasaporte", "partida" => "Partida de nacimiento" }.freeze
  # Quien «descartó» un envío que el obispo reemplazó mandando otro para el mismo joven (BishopFormsController).
  REPLACED_BY = "el obispo, que mandó otro más nuevo".freeze
  STATUS_LABELS = { "pending" => "Por revisar", "approved" => "Aprobado", "discarded" => "Descartado" }.freeze

  # Las fotos llegan achicadas por el navegador (avatar_preview_controller.js); si no, igual tienen un tope.
  IMAGE_TYPES = %w[image/jpeg image/png image/webp image/heic image/heif].freeze
  MAX_BYTES = 15.megabytes

  has_one_attached :document_photo
  has_one_attached :portrait

  # Cédula y pasaporte en mayúsculas y sin guiones ni espacios, como la ficha (Participant#identity_document); la
  # partida trae tomo y folio, así que solo se le quitan los espacios de más.
  before_validation :normalize_document_number

  # Sin documento (includes_document falso) el envío es solo la foto del joven: no lleva tipo, número ni foto del documento.
  validates :document_type, presence: true, if: :includes_document?
  validates :document_number, presence: { message: "es obligatorio" }, if: :includes_document?
  validates :document_number, format: { with: /\A\d{13}[A-Z]\z/, message: "no parece una cédula: son 13 números y una letra al final (001-010203-1000A)" },
                              if: -> { includes_document? && cedula? && document_number.present? }
  validates :document_number, format: { with: /\A[A-Z0-9]{5,15}\z/, message: "no parece un pasaporte: de 5 a 15 letras y números" },
                              if: -> { includes_document? && pasaporte? && document_number.present? }
  validates :document_number, length: { maximum: 80 }
  validates :typed_name, length: { maximum: 120 }
  validate :someone_chosen
  validate :document_photo_present, on: :create, if: :includes_document?
  validate :portrait_present, on: :create, unless: :includes_document?
  validate :images_ok

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def document_type_label
    includes_document? ? DOCUMENT_TYPE_LABELS.fetch(document_type.to_s, document_type.to_s) : "Solo foto"
  end

  def status_label
    STATUS_LABELS.fetch(status, status)
  end

  # A quién corresponde: la ficha elegida o, si el obispo no lo encontró en la lista, lo que escribió.
  def name
    participant&.full_name || typed_name.presence || "Sin nombre"
  end

  # 0010101900001A → 001-010190-0001A, como la ficha.
  def formatted_document_number
    cedula? && document_number.to_s.match?(/\A\d{13}[A-Z]\z/) ? "#{document_number[0, 3]}-#{document_number[3, 6]}-#{document_number[9, 5]}" : document_number
  end

  # Lo que el revisor tiene que saber antes de aprobar: { text:, blocking:, match: }. Lo que bloquea impide aprobar.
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
    if !includes_document?
      # nada que decir del número: no se mandó
    elsif current.present? && current == number_for_ficha
      list << { text: "Su ficha ya tiene este mismo número.", blocking: false }
    elsif current.present?
      list << { text: "Su ficha tiene otro número (#{participant.formatted_identity_document}): se reemplaza.", blocking: false }
    end

    if includes_document? && cedula? && (born = cedula_birth_date) && participant.birth_date && born != participant.birth_date
      list << { text: "La cédula dice que nació el #{born.strftime("%d/%m/%Y")}, y su ficha, el #{participant.birth_date.strftime("%d/%m/%Y")}.", blocking: false }
    end

    if portrait.attached? && participant.avatar.attached?
      text = includes_document? ? "Ya tiene foto en su ficha: la nueva la reemplaza solo si lo marcas." : "Ya tiene foto en su ficha: al aprobar, la nueva la reemplaza."
      list << { text: text, blocking: false }
    end

    others = DocumentSubmission.pending.where(participant: participant).where.not(id: id).count
    list << { text: "Hay #{others == 1 ? "otro envío" : "#{others} envíos más"} por revisar para este joven.", blocking: false } if others.positive?
    list
  end

  def blocking?
    issues.any? { |issue| issue[:blocking] }
  end

  # Pasa el número a la ficha (y el retrato a su foto, si use_portrait). La ficha se guarda sin sus otras
  # validaciones: le faltaría la talla o el barrio a una ficha vieja, y eso no es lo que se está revisando.
  # Falso (con el motivo en errors) si algo lo bloquea.
  def approve!(by_name:, use_portrait:)
    if (blocking = issues.find { |issue| issue[:blocking] })
      errors.add(:base, blocking[:text])
      return false
    end

    transaction do
      participant.identity_document = number_for_ficha if includes_document?
      participant.avatar.attach(portrait.blob) if use_portrait && portrait.attached?
      participant.save!(validate: false)
      update!(status: :approved, reviewed_by_name: by_name, reviewed_at: Time.current)
    end
    true
  end

  def discard!(by_name:)
    update!(status: :discarded, reviewed_by_name: by_name, reviewed_at: Time.current)
  end

  # El número como lo guarda la ficha (Participant normaliza igual: sin nada que no sea letra o número).
  def number_for_ficha
    return unless includes_document?

    document_number.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence
  end

  # La cédula nicaragüense lleva la fecha de nacimiento en sus números 4 a 9 (ddmmaa).
  def cedula_birth_date
    digits = document_number.to_s[3, 6]
    return unless digits&.match?(/\A\d{6}\z/)

    day, month, year = digits[0, 2].to_i, digits[2, 2].to_i, digits[4, 2].to_i
    century = year > Date.current.year % 100 ? 1900 : 2000
    Date.new(century + year, month, day)
  rescue Date::Error
    nil
  end

  private
    def holder_of_number
      number = number_for_ficha
      Participant.where(identity_document: number).where.not(id: participant_id).first if number
    end

    def normalize_document_number
      self.document_type = self.document_number = nil unless includes_document?
      self.document_number = if partida?
        document_number.to_s.squish.presence
      else
        document_number.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence
      end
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

    def images_ok
      { document_photo: document_photo, portrait: portrait }.each do |field, attachment|
        next unless attachment.attached?

        blob = attachment.blob
        errors.add(field, "tiene que ser una imagen (JPG, PNG o HEIC)") unless IMAGE_TYPES.include?(blob.content_type)
        errors.add(field, "pesa demasiado: hasta #{MAX_BYTES / 1.megabyte} MB") if blob.byte_size > MAX_BYTES
      end
    end
end
