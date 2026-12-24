class BishopLink < ApplicationRecord
  has_many :submissions, class_name: "DocumentSubmission", dependent: :destroy

  has_secure_token :token, length: 36

  enum :stake, Participant.stakes, prefix: true, validate: true
  enum :ward, Participant.wards, prefix: true, validate: true

  enum :requests, { ambos: 0, solo_foto: 1, solo_documento: 2 }, prefix: :asks, validate: true
  REQUEST_LABELS = { "ambos" => "Documento y foto del joven", "solo_foto" => "Solo la foto del joven",
                     "solo_documento" => "Solo el documento" }.freeze
  REQUEST_HINTS = { "ambos" => "Número, foto del documento y, si la tiene, foto del joven. A quien ya tiene número en su ficha se le pide solo la foto.",
                    "solo_foto" => "Para los barrios de los que ya tenemos el documento: solo la foto de cada joven para su ficha.",
                    "solo_documento" => "Número y foto del documento, sin la foto del joven." }.freeze

  before_validation -> { self.stake = Participant::WARDS_BY_STAKE.find { |_, wards| wards.include?(ward) }&.first if ward.present? && Participant.wards.key?(ward.to_s) }

  validates :stake, :ward, :expires_on, :created_by_name, presence: true
  validate :ward_in_stake

  scope :recent, -> { order(created_at: :desc, id: :desc) }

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

  def requests_label
    REQUEST_LABELS.fetch(requests.to_s)
  end

  def asks_document?
    !asks_solo_foto?
  end

  def asks_portrait?
    !asks_solo_documento?
  end

  def document_needed_for?(participant)
    asks_document? && (participant.nil? || participant.identity_document.blank?)
  end

  def nothing_needed_for?(participant)
    asks_solo_documento? && participant.identity_document.present?
  end

  def place_label
    "#{ward_label} · #{Participant.stake_short_name(stake)}"
  end

  def jovenes
    Participant.jovenes.where(stake: stake, ward: ward).order(:first_name, :last_name)
  end

  JOVEN_STATUS_LABELS = { listo: "Listo", revision: "En revisión", reenviar: "Volver a enviar", falta: "Falta", completo: "Ya está" }.freeze

  def joven_statuses
    found = submissions.where.not(participant_id: nil).distinct.pluck(:participant_id, :status).group_by(&:first)
    found.transform_values do |pairs|
      statuses = pairs.map(&:last)
      if statuses.include?("pending") then :revision
      elsif statuses.include?("approved") then :listo
      else :reenviar
      end
    end
  end

  def typed_submissions_count
    submissions.where(participant_id: nil).where.not(status: :discarded).count
  end

  private
    def ward_in_stake
      return if stake.blank? || ward.blank?

      errors.add(:ward, "no es de esa estaca") unless Participant::WARDS_BY_STAKE.fetch(stake, []).include?(ward)
    end
end
