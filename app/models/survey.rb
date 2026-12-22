# Una encuesta o formulario hecho dentro de la app (SurveysController). Lo que pide cambia de una a otra, así que
# sus preguntas viven en `fields` (jsonb) y las respuestas en SurveyResponse#answers, por el id de cada pregunta:
#   { "id" => "k3x9q2ab", "type" => "single_choice", "label" => "¿Qué talla?", "help" => "", "required" => true,
#     "options" => [ "S", "M", "L" ] }
# El id no cambia aunque se reescriba la pregunta, así las respuestas que ya llegaron siguen en su lugar.
# La responden quienes tienen cuenta (todos, solo el staff o ciertos roles), una vez cada quien.
class Survey < ApplicationRecord
  FIELD_TYPES = {
    "short_text" => { label: "Respuesta corta", icon: "text-cursor-input" },
    "long_text" => { label: "Párrafo", icon: "text-align-start" },
    "single_choice" => { label: "Una opción", icon: "circle-dot" },
    "multiple_choice" => { label: "Varias opciones", icon: "square-check" },
    "yes_no" => { label: "Sí o no", icon: "toggle-left" },
    "number" => { label: "Número", icon: "hash" },
    "date" => { label: "Fecha", icon: "calendar-days" },
    "file" => { label: "Archivo", icon: "paperclip" }
  }.freeze
  CHOICE_TYPES = %w[single_choice multiple_choice].freeze
  MAX_FIELDS = 40
  MAX_OPTIONS = 30
  STATUS_LABELS = { "borrador" => "Borrador", "abierta" => "Abierta", "cerrada" => "Cerrada" }.freeze
  AUDIENCE_LABELS = { "todos" => "Todos", "staff" => "Todo el staff", "por_roles" => "Ciertos roles" }.freeze
  # El director de logística hace encuestas solo para su comité.
  LOGISTICS_ROLES = %w[logistica director_logistica].freeze

  belongs_to :created_by, class_name: "Participant", optional: true
  has_many :responses, class_name: "SurveyResponse", dependent: :destroy

  enum :audience, { todos: 0, staff: 1, por_roles: 2 }, prefix: true, validate: true
  enum :status, { borrador: 0, abierta: 1, cerrada: 2 }, validate: true

  normalizes :title, with: ->(value) { value.squish }
  normalizes :description, with: ->(value) { value.strip.presence }

  before_validation :keep_only_the_chosen_audience

  validates :title, presence: { message: "es obligatorio" }, length: { maximum: 150 }
  validate :fields_are_valid
  validate :roles_listed_for_role_surveys
  validate :has_fields_once_published

  scope :recent, -> { order(created_at: :desc) }

  # Las que una persona puede ver para responder (abiertas o ya cerradas, nunca borradores) según a quién van.
  scope :for_participant, ->(participant) {
    next none if participant.nil?

    base = where.not(status: :borrador)
    aimed = base.audience_todos
    aimed = aimed.or(base.audience_staff) unless participant.joven?
    aimed.or(base.audience_por_roles.where("surveys.target_roles && ARRAY[?]::varchar[]", [ participant.rol.to_s ]))
  }

  # Una pregunta nueva, vacía, con su id. El constructor (survey_builder_controller.js) arma las suyas igual.
  def self.new_field_id
    SecureRandom.alphanumeric(8).downcase
  end

  # Las preguntas llegan del constructor como JSON. Se guarda solo lo que se conoce; el id se respeta si es
  # válido (así las respuestas siguen en su pregunta) y una pregunta sin tipo conocido se deja para la validación.
  def fields=(value)
    value = JSON.parse(value) if value.is_a?(String)
    super(Array(value).map { |field| clean_field(field.to_h.stringify_keys) })
  rescue JSON::ParserError
    errors.add(:fields, "no se pudieron leer")
    super([])
  end

  def field(id)
    fields.find { |field| field["id"] == id }
  end

  def file_fields
    fields.select { |field| field["type"] == "file" }
  end

  def accepting_responses?
    abierta? && (closes_on.nil? || closes_on >= Date.current)
  end

  # Abierta pero con la fecha de cierre ya pasada: para la persona está cerrada.
  def effective_status
    abierta? && !accepting_responses? ? "cerrada" : status
  end

  def status_label
    STATUS_LABELS.fetch(effective_status)
  end

  def audience_label
    return AUDIENCE_LABELS.fetch(audience) unless audience_por_roles?

    target_roles.map { |role| Participant.role_label(role) }.to_sentence
  end

  # A quién va: los participantes del público (sin los jóvenes de práctica ni la reserva, por el default_scope).
  def audience_participants
    case audience
    when "todos" then Participant.where(rol: Participant.rols.keys)
    when "staff" then Participant.staff
    else Participant.where(rol: target_roles)
    end
  end

  # Quiénes deben responder: los del público que tienen cuenta (sin cuenta no pueden entrar a responder).
  def expected_respondents
    audience_participants.joins(:user)
  end

  def missing_respondents
    expected_respondents.where.not(id: responses.select(:participant_id))
  end

  def aimed_at?(participant)
    return false if participant.nil?

    case audience
    when "todos" then true
    when "staff" then !participant.joven?
    else target_roles.include?(participant.rol.to_s)
    end
  end

  # Abrirla: queda para responder y avisa a su público por la campana (y push).
  def publish!(by:)
    update!(status: :abierta, published_at: Time.current, closed_at: nil)
    Alert.create!(
      title: "Nueva encuesta: #{title}",
      body: [ description.presence&.truncate(200), closes_on && "Respóndela antes del #{closes_on.strftime('%d/%m/%Y')}." ].compact.join("\n").presence || "Tócala para responderla.",
      audience: audience_todos? ? :todos : :por_roles,
      target_roles: audience_staff? ? staff_roles : target_roles,
      priority: :informativa,
      source: :encuesta,
      link_path: Rails.application.routes.url_helpers.survey_path(self),
      sender: by&.participant,
      sender_name: by&.participant&.full_name || "Administrador del sistema"
    )
  end

  def close!
    update!(status: :cerrada, closed_at: Time.current)
  end

  # Volver a abrirla no avisa otra vez: ya la conocen.
  def reopen!
    update!(status: :abierta, closed_at: nil, closes_on: (closes_on if closes_on.nil? || closes_on >= Date.current))
  end

  # The audit log labels its target by #name.
  def name
    title
  end

  private
    def staff_roles
      Participant.rols.keys - [ "joven" ]
    end

    def clean_field(raw)
      type = raw["type"].to_s
      field = {
        "id" => raw["id"].to_s.match?(/\A[a-z0-9]{8}\z/) ? raw["id"].to_s : self.class.new_field_id,
        "type" => type,
        "label" => raw["label"].to_s.squish.first(300),
        "help" => raw["help"].to_s.squish.first(500),
        "required" => ActiveModel::Type::Boolean.new.cast(raw["required"]) || false
      }
      if CHOICE_TYPES.include?(type)
        options = raw["options"].is_a?(String) ? raw["options"].lines : Array(raw["options"])
        field["options"] = options.map { |option| option.to_s.squish.first(200) }.compact_blank.uniq
      end
      field
    end

    def fields_are_valid
      errors.add(:base, "Una encuesta tiene como mucho #{MAX_FIELDS} preguntas.") if fields.size > MAX_FIELDS
      fields.each_with_index do |field, index|
        where = "La pregunta #{index + 1}"
        errors.add(:base, "#{where} no tiene un tipo válido.") unless FIELD_TYPES.key?(field["type"])
        errors.add(:base, "#{where} no tiene texto.") if field["label"].blank?
        next unless CHOICE_TYPES.include?(field["type"])

        errors.add(:base, "#{where} necesita al menos dos opciones.") if field["options"].size < 2
        errors.add(:base, "#{where} tiene más de #{MAX_OPTIONS} opciones.") if field["options"].size > MAX_OPTIONS
      end
      errors.add(:base, "Hay dos preguntas con el mismo id.") if fields.map { |field| field["id"] }.uniq.size != fields.size
    end

    def keep_only_the_chosen_audience
      self.target_roles = audience_por_roles? ? (Array(target_roles).compact_blank.map(&:to_s) & Participant.rols.keys).uniq : []
    end

    def roles_listed_for_role_surveys
      errors.add(:base, "Marca al menos un rol que deba responderla.") if audience_por_roles? && target_roles.empty?
    end

    def has_fields_once_published
      errors.add(:base, "Agrega al menos una pregunta antes de abrirla.") if !borrador? && fields.empty?
    end
end
