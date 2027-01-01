class VideoTutorial < ApplicationRecord
  include PlayableVideo

  enum :category, { primeros_pasos: 0, registro: 1, compania: 2, cuartos: 3, cuidado: 4, documentos: 5, logistica: 6, direccion: 7 },
       prefix: true, validate: true

  CATEGORY_LABELS = {
    "primeros_pasos" => "Primeros pasos", "registro" => "Registrar y recibir jóvenes", "compania" => "Mi compañía", "cuartos" => "Cuartos",
    "cuidado" => "Enfermería y conteo", "documentos" => "Documentos", "logistica" => "Logística", "direccion" => "Dirigir el evento"
  }.freeze

  PERMISSIONS = {
    "registro" => [ "Registro de llegada", :checkin_registrar? ],
    "ordenar_cuartos" => [ "Ordenar cuartos", :rooms_manager? ],
    "atender_enfermeria" => [ "Atender enfermería", :infirmary_operator? ],
    "documentos" => [ "Avance de documentos", :document_tracking_viewer? ],
    "inventario" => [ "Inventario", :inventory_member? ],
    "finanzas" => [ "Finanzas", :finance_viewer? ],
    "asignaciones" => [ "Asignaciones", :assignment_delegator? ],
    "alertas" => [ "Enviar alertas", :alert_manager? ],
    "comidas" => [ "Comidas", :meals_manager? ]
  }.freeze

  AUDIENCE_LABELS = Participant::ROLE_LABELS.merge("hotel" => "Personal del hotel").freeze

  INSTALL_PLATFORMS = { "android" => "Android", "ios" => "iPhone" }.freeze

  normalizes :roles, with: ->(roles) { AUDIENCE_LABELS.keys & roles }
  normalizes :permission, with: ->(permission) { permission.presence }

  validates :roles, presence: { message: "Elige al menos un rol." }
  validates :permission, inclusion: { in: PERMISSIONS.keys }, allow_nil: true

  normalizes :install_platform, with: ->(platform) { platform.presence }
  validates :install_platform, inclusion: { in: INSTALL_PLATFORMS.keys }, allow_nil: true,
                               uniqueness: { allow_nil: true, message: "Ya hay otro video para instalar en ese teléfono." }

  scope :for_installing, -> { where.not(install_platform: nil) }
  scope :in_order, -> { order(:category, created_at: :desc, id: :desc) }

  def self.for_user(user)
    return where("'hotel' = ANY(video_tutorials.roles)") if user&.hotel?

    participant = user&.participant
    return none unless participant

    allowed = PERMISSIONS.filter_map { |key, (_, check)| key if user.public_send(check) }
    where("? = ANY(video_tutorials.roles)", participant.rol).where(permission: [ nil, *allowed ])
  end

  def self.visible_to(user)
    user&.full_access? ? all : for_user(user)
  end

  def category_label
    CATEGORY_LABELS.fetch(category)
  end

  def permission_label
    PERMISSIONS.dig(permission, 0)
  end

  def audience_label
    return "Todos" if (Participant::ROLE_LABELS.keys - roles).empty?
    return "Todo el staff" if roles.sort == (Participant::ROLE_LABELS.keys - [ "joven" ]).sort

    roles.map { |rol| AUDIENCE_LABELS.fetch(rol) }.to_sentence(two_words_connector: " y ", last_word_connector: " y ")
  end
end
