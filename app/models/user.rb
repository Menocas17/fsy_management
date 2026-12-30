class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :alert_dismissals, dependent: :delete_all
  belongs_to :participant, optional: true

  THEMES = %w[rosa].freeze
  validates :theme, inclusion: { in: THEMES }, allow_nil: true

  INVITATION_VALID_FOR = 7.days

  generates_token_for :invitation, expires_in: INVITATION_VALID_FOR do
    password_salt&.last(10)
  end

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
    superadmin? || participant.present?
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

  def full_access?
    return true if superadmin?
    return true if full_access_granted? && participant.present? && !participant.joven?

    participant&.coordinador? || participant&.director? || false
  end

  def full_access_by_role?
    superadmin? || participant&.coordinador? || participant&.director? || false
  end

  def self.full_access_candidates
    joins(:participant).where(superadmin: false, full_access_granted: false)
                       .where.not(participants: { rol: %i[joven director coordinador] })
                       .includes(:participant).order("participants.first_name", "participants.last_name")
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
    participant&.staff_member? && !participant.auxiliar? && !full_access? || false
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
    full_access? || %w[director_logistica auxiliar consejero consejero_asistente].include?(participant&.rol.to_s)
  end

  def admin_or_staff_manager?
    full_access? || participant&.director_logistica? || false
  end

  def alert_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador? || participant&.director_logistica?
  end

  PREPARER_ROLES = %w[consejero consejero_asistente auxiliar].freeze

  def activity_preparer?
    PREPARER_ROLES.include?(participant&.rol)
  end

  def activity_notes_writer?
    participant.present? && !participant.joven?
  end

  def account_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador? || participant&.director_logistica? || false
  end

  def event_readiness_viewer?
    return true if superadmin?

    participant&.director? || participant&.coordinador? || participant&.director_logistica? || false
  end

  def agenda_manager?
    return true if superadmin?
    participant&.director? || participant&.coordinador?
  end

  def scan_manager?
    full_access? || participant&.director_logistica? || false
  end

  def checkin_registrar?
    return true if full_access? || participant&.director_logistica?

    checkin_member?
  end

  def checkin_member?
    return true if checkin_access_granted? && participant.present? && !participant.joven?

    participant&.logistica? && participant.logistics_area&.checkin? || false
  end

  def self.checkin_access_candidates
    joins(:participant).where(superadmin: false, full_access_granted: false, checkin_access_granted: false)
                       .where.not(participants: { rol: %i[joven director coordinador] })
                       .includes(:participant).order("participants.first_name", "participants.last_name")
                       .reject(&:checkin_member?)
  end

  def finance_member?
    participant&.logistica? && participant.logistics_area&.finance? || false
  end

  def food_member?
    participant&.logistica? && participant.logistics_area&.food? || false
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
    full_access? || checkin_member?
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
    full_access? || checkin_member? || participant&.director_logistica? || false
  end

  def self_registrations_reviewer?
    full_access? || checkin_member?
  end


  def identity_photo_viewer?
    checkin_registrar?
  end

  def rooms_manager?
    full_access? || participant&.director_logistica? || false
  end

  def room_occupants_hidden?
    jovenes_hidden? && !rooms_manager?
  end

  def logistics_areas_manager?
    full_access? || participant&.director_logistica? || false
  end

  def finance_operator?
    finance_member? || participant&.director_logistica? || false
  end

  def expense_approver?
    superadmin? || participant&.director? || participant&.director_logistica? || false
  end

  def finance_viewer?
    finance_operator? || expense_approver? || full_access?
  end

  def finance_configurator?
    full_access? || participant&.director_logistica? || false
  end

  def inventory_member?
    full_access? || participant&.logistica? || participant&.director_logistica? || false
  end

  def night_attendance_viewer?
    general_night_attendance_viewer? || participant&.branch_staff? || false
  end

  def general_night_attendance_viewer?
    full_access? || participant&.director_logistica? || (night_panel_access_granted? && participant&.auxiliar?) || false
  end

  def self.night_panel_access_candidates
    joins(:participant).where(superadmin: false, full_access_granted: false, night_panel_access_granted: false)
                       .where(participants: { rol: :auxiliar })
                       .includes(:participant).order("participants.first_name", "participants.last_name")
  end

  def reports_viewer?
    full_access? || participant&.director_logistica? || false
  end

  def unread_alerts_count
    Alert.inbox_for(self).unread_for(self).count
  end

  def full_name
    participant&.full_name || "Super Administrador"
  end

  def rol
    participant&.rol || "superadmin"
  end

  def role_label
    participant ? participant.role_label : "Superadmin"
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
