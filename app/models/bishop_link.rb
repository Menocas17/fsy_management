# Un enlace público para el obispo de un barrio: abre el formulario de documentos de identidad (BishopFormsController)
# sin iniciar sesión. El token es la llave: largo, se puede revocar y vence. Quien lo tiene ve solo los nombres de
# los jóvenes de ese barrio, para elegir a quién manda; nada de lo que ya está en sus fichas.
class BishopLink < ApplicationRecord
  has_many :submissions, class_name: "DocumentSubmission", dependent: :destroy

  has_secure_token :token, length: 36

  # Los mismos números que la ficha (Participant.stakes / wards); con prefijo porque los nombres se repiten.
  enum :stake, Participant.stakes, prefix: true, validate: true
  enum :ward, Participant.wards, prefix: true, validate: true

  # Cada barrio o rama es de una sola estaca: el formulario pide solo el barrio.
  before_validation -> { self.stake = Participant::WARDS_BY_STAKE.find { |_, wards| wards.include?(ward) }&.first if ward.present? && Participant.wards.key?(ward.to_s) }

  validates :stake, :ward, :expires_on, :created_by_name, presence: true
  validate :ward_in_stake

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  # El enlace que se abre: existe, no está revocado y no venció. nil si no.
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

  def ward_label
    Participant.ward_label(ward)
  end

  def place_label
    "#{ward_label} · #{Participant.stake_short_name(stake)}"
  end

  # Los jóvenes que el obispo puede elegir: los de su barrio.
  def jovenes
    Participant.jovenes.where(stake: stake, ward: ward).order(:first_name, :last_name)
  end

  # Cómo va cada joven de la lista, por lo que se mandó por este enlace: :revision (hay uno por revisar), :listo (aprobado),
  # :reenviar (lo descartaron y no hay otro) o :falta. Lo que ve el obispo para saber quiénes le faltan.
  JOVEN_STATUS_LABELS = { listo: "Listo", revision: "En revisión", reenviar: "Volver a enviar", falta: "Falta" }.freeze

  def joven_statuses
    found = submissions.where.not(participant_id: nil).distinct.pluck(:participant_id, :status).group_by(&:first)
    found.transform_values do |pairs|
      statuses = pairs.map(&:last)
      # Uno por revisar es siempre el más reciente (al mandar otro se descartan los anteriores sin revisar).
      if statuses.include?("pending") then :revision
      elsif statuses.include?("approved") then :listo
      else :reenviar
      end
    end
  end

  # Los que el obispo mandó escribiendo el nombre porque no estaban en la lista (no se descartaron).
  def typed_submissions_count
    submissions.where(participant_id: nil).where.not(status: :discarded).count
  end

  private
    def ward_in_stake
      return if stake.blank? || ward.blank?

      errors.add(:ward, "no es de esa estaca") unless Participant::WARDS_BY_STAKE.fetch(stake, []).include?(ward)
    end
end
