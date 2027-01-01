class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :alert_dismissals, dependent: :delete_all
  belongs_to :participant, optional: true

  # Los reemplaza access_grants; se borran cuando ya no corra una versión que los lea.
  self.ignored_columns += %w[full_access_granted checkin_access_granted night_panel_access_granted]

  normalizes :access_grants, with: ->(keys) { AccessCatalog::KEYS.intersection(keys.map(&:to_s)) }

  scope :with_grant, ->(key) { where("users.access_grants @> ARRAY[?]::varchar[]", key.to_s) }
  scope :with_any_grant, -> { where("cardinality(users.access_grants) > 0") }
  scope :grantable, -> { joins(:participant).where(superadmin: false).where.not(participants: { rol: :joven }) }

  THEMES = %w[rosa].freeze
  validates :theme, inclusion: { in: THEMES }, allow_nil: true

  INVITATION_VALID_FOR = 7.days

  generates_token_for :invitation, expires_in: INVITATION_VALID_FOR do
    password_salt&.last(10)
  end

  validates :hotel_name, length: { maximum: 80 }
  validates :hotel_name, absence: true, if: -> { superadmin? || participant_id.present? }
  normalizes :hotel_name, with: ->(name) { name.squish.presence }

  scope :hotel, -> { where.not(hotel_name: nil) }
  scope :of_the_event, -> { where(hotel_name: nil) }

  validates :password, length: { minimum: 8 }, allow_nil: true
  validate :password_complexity
  validates :email_address, presence: true, uniqueness: true,
                            format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true }
  validates :participant_id, uniqueness: true, allow_nil: true
  validates :email_address, confirmation: { case_sensitive: false }

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  def theme_greeting_pending?
    theme.present? && theme_greeted_at.nil?
  end

  def linked?
    superadmin? || participant.present? || hotel?
  end

  def hotel?
    hotel_name.present?
  end

  def self.create_for_participant(participant, email:, email_confirmation:)
    create(participant: participant, email_address: email, email_address_confirmation: email_confirmation.to_s.strip,
           password: random_password)
  end

  def revoke_password!
    transaction do
      update!(password: self.class.random_password)
      sessions.destroy_all
    end
  end

  def self.stand_in_for(participant)
    participant.user || new(participant: participant, email_address: "ver-como@fsy.invalid").tap(&:readonly!)
  end

  def self.hotel_stand_in
    new(hotel_name: "Personal del hotel", email_address: "ver-como@fsy.invalid").tap(&:readonly!)
  end

  def signed_in!
    update_column(:first_signed_in_at, Time.current) if first_signed_in_at.nil?
  end

  def signed_in_before?
    first_signed_in_at.present?
  end

  def invitation_token
    generate_token_for(:invitation)
  end

  def self.random_password
    "#{SecureRandom.base58(24)}A1!"
  end

  def granted?(key)
    access_grants.include?(key.to_s) && participant.present? && !participant.joven?
  end

  def full_access?
    return true if superadmin?
    return true if granted?(:total)

    participant&.coordinador? || participant&.director? || false
  end

  def full_access_by_role?
    superadmin? || participant&.coordinador? || participant&.director? || false
  end

  def simple_mode?
    simple_mode
  end

  def view_as_allowed?
    superadmin? || (participant.present? && ViewAsAccess.enabled?(participant.rol))
  end

  def company_reveal_manager?
    full_access_by_role?
  end

  def tv_screen_manager?
    company_reveal_manager? || scan_manager?
  end

  def company_hidden?
    return @company_hidden if defined?(@company_hidden)

    @company_hidden = staff_without_full_access? && !CompanyReveal.open? || false
  end

  def jovenes_hidden?
    return @jovenes_hidden if defined?(@jovenes_hidden)

    @jovenes_hidden = staff_without_full_access? && !checkin_member? && !CompanyReveal.jovenes_open? || false
  end

  def staff_without_full_access?
    participant&.staff_member? && !early_viewer? || false
  end

  def early_viewer?
    full_access? || participant&.auxiliar? || granted?(:abierto)
  end

  def counselor_company_hidden?
    company_hidden? && participant.consejero?
  end

  def company_coming_soon?
    return @company_coming_soon if defined?(@company_coming_soon)

    @company_coming_soon = participant&.joven? && !CompanyReveal.open_to_jovenes? || false
  end

  def global_searcher?
    full_access? || participant&.director_logistica? || false
  end

  def assignment_delegator?
    general_assignment_delegator? || %w[director_logistica consejero].include?(participant&.rol.to_s)
  end

  def general_assignment_delegator?
    full_access? || participant&.branch_staff? || granted?(:asignaciones)
  end

  def audit_log_viewer?
    full_access? || participant&.director_logistica? || granted?(:historial)
  end

  def alert_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador? || participant&.director_logistica? || granted?(:alertas)
  end

  PREPARER_ROLES = %w[consejero consejero_asistente auxiliar].freeze

  def activity_preparer?
    PREPARER_ROLES.include?(participant&.rol)
  end

  def activity_notes_writer?
    hotel? || participant.present? && !participant.joven?
  end

  def account_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador? || participant&.director_logistica? || granted?(:cuentas)
  end

  def event_readiness_viewer?
    return true if superadmin?

    participant&.director? || participant&.coordinador? || participant&.director_logistica? || granted?(:preparacion)
  end

  def agenda_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador? || granted?(:agenda)
  end

  def scan_manager?
    full_access? || participant&.director_logistica? || granted?(:registros)
  end

  def checkin_registrar?
    return true if full_access? || participant&.director_logistica?

    checkin_member?
  end

  def checkin_member?
    return true if granted?(:registro)

    participant&.logistica? && participant.logistics_area&.checkin? || false
  end

  def finance_member?
    participant&.logistica? && participant.logistics_area&.finance? || false
  end

  def food_member?
    participant&.logistica? && participant.logistics_area&.food? || false
  end

  def meals_manager?
    full_access? || participant&.director_logistica? || food_member? || granted?(:comidas)
  end

  def nursing_member?
    participant&.logistica? && participant.logistics_area&.nursing? || false
  end

  def infirmary_operator?
    full_access? || nursing_member?
  end

  def infirmary_viewer?
    superadmin? || participant&.staff_member? || false
  end

  def rooms_viewer?
    superadmin? || participant&.staff_member? || false
  end

  def reserve_manager?
    full_access?
  end

  def bishop_forms_manager?
    checkin_committee? || granted?(:documentos)
  end

  def document_tracking_viewer?
    bishop_forms_manager? || followed_stakes.any?
  end

  def followed_stakes
    @followed_stakes ||= participant ? participant.stake_followers.pluck(:stake) : []
  end

  def tracked_stakes
    bishop_forms_manager? ? Participant.stakes.keys : followed_stakes
  end

  def registration_links_manager?
    full_access? || checkin_member? || participant&.director_logistica? || granted?(:autorregistro)
  end

  def self_registrations_reviewer?
    checkin_committee? || granted?(:autorregistro)
  end


  def identity_photo_viewer?
    checkin_registrar?
  end

  def rooms_manager?
    full_access? || participant&.director_logistica? || granted?(:cuartos)
  end

  def room_occupants_hidden?
    jovenes_hidden? && !rooms_manager?
  end

  def logistics_areas_manager?
    full_access? || participant&.director_logistica? || granted?(:areas)
  end

  def finance_operator?
    finance_member? || participant&.director_logistica? || granted?(:gastos)
  end

  def expense_approver?
    superadmin? || participant&.director? || participant&.director_logistica? || false
  end

  def finance_viewer?
    finance_operator? || expense_approver? || full_access? || granted?(:finanzas)
  end

  def finance_configurator?
    full_access? || participant&.director_logistica? || false
  end

  def inventory_member?
    inventory_manager? || participant&.logistica? || granted?(:inventario)
  end

  def inventory_manager?
    full_access? || participant&.director_logistica? || granted?(:inventarios)
  end

  def night_attendance_viewer?
    general_night_attendance_viewer? || participant&.branch_staff? || false
  end

  def general_night_attendance_viewer?
    full_access? || participant&.director_logistica? || granted?(:conteo)
  end

  def reports_viewer?
    participant_reports_viewer? || participant_importer? || participant&.director_logistica? || false
  end

  def participant_reports_viewer?
    full_access? || granted?(:reportes)
  end

  def participant_importer?
    full_access? || participant&.director_logistica? || granted?(:cargar)
  end

  def content_manager?
    full_access? || granted?(:contenido)
  end

  def checkin_committee?
    full_access? || checkin_member?
  end

  def unread_alerts_count
    Alert.inbox_for(self).unread_for(self).count
  end

  def full_name
    participant&.full_name || hotel_name || "Super Administrador"
  end

  def rol
    participant&.rol || (hotel? ? "hotel" : "superadmin")
  end

  def role_label
    return participant.role_label if participant

    hotel? ? "Hotel" : "Superadmin"
  end

  private
  def password_complexity
    return if password.blank?

    unless password.match?(/\d/)
      errors.add :password, "debe incluir al menos un número."
    end

    unless password.match?(/[A-Z]/)
      errors.add :password, "debe incluir al menos una letra mayúscula."
    end

    unless password.match?(/[[:punct:]]/)
      errors.add :password, "debe incluir al menos un carácter especial."
    end
  end
end
