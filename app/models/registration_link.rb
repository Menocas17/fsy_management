class RegistrationLink < ApplicationRecord
  ROLES = %w[joven consejero consejero_asistente auxiliar logistica director_logistica].freeze

  belongs_to :logistics_area, optional: true
  has_many :registrations, class_name: "SelfRegistration", dependent: :destroy

  has_secure_token :token, length: 36

  enum :rol, Participant.rols, prefix: :for, validate: true

  before_validation -> { self.logistics_area = nil unless for_logistica? }
  validates :expires_on, :created_by_name, presence: true
  validates :rol, inclusion: { in: ROLES, message: "no se puede autorregistrar" }
  validates :title, length: { maximum: 80 }

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  def self.roles_for(user)
    return ROLES if user&.full_access?
    roles = []
    roles << "joven" if user&.self_registrations_reviewer?
    roles << "logistica" if user&.participant&.director_logistica?
    roles
  end

  def self.find_active(token)
    link = find_by(token: token.to_s) if token.present?
    link if link&.active?
  end

  def active?
    revoked_at.nil? && !expired?
  end

  def expired?
    expires_on < Date.current
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def role_label
    Participant.role_label(rol)
  end

  def audience_label
    [ role_label, logistics_area&.name ].compact.join(" · ")
  end

  def display_title
    title.presence || audience_label
  end

  def staff?
    !for_joven?
  end
end
