class BishopLink < ApplicationRecord
  has_many :submissions, class_name: "DocumentSubmission", dependent: :destroy

  has_secure_token :token, length: 36

  enum :stake, Participant.stakes, prefix: true, validate: true
  enum :ward, Participant.wards, prefix: true, validate: true

  enum :requests, { ambos: 0, solo_foto: 1, solo_documento: 2, ninguno: 3 }, prefix: :asks, validate: true
  REQUEST_LABELS = { "ambos" => "Documento y foto del joven", "solo_foto" => "Solo la foto del joven",
                     "solo_documento" => "Solo el documento", "ninguno" => "Nada de identidad" }.freeze
  REQUEST_HINTS = { "ambos" => "Número, foto del documento y, si la tiene, foto del joven. A quien ya tiene número en su ficha se le pide solo la foto.",
                    "solo_foto" => "Para los barrios de los que ya tenemos el documento: solo la foto de cada joven para su ficha.",
                    "solo_documento" => "Número y foto del documento, sin la foto del joven.",
                    "ninguno" => "Para pedir solo los permisos firmados." }.freeze
  PERMITS_LABEL = "Permisos firmados".freeze
  PERMITS_HINT = "El formulario de inscripción y la autorización, firmados: foto o PDF. A quien ya los tiene en su ficha no se le piden.".freeze

  before_validation -> { self.stake = Participant::WARDS_BY_STAKE.find { |_, wards| wards.include?(ward) }&.first if ward.present? && Participant.wards.key?(ward.to_s) }

  validates :stake, :ward, :expires_on, :created_by_name, presence: true
  validate :ward_in_stake
  validate -> { errors.add(:base, "Elige qué pide el enlace: algo de identidad o los permisos firmados.") }, if: -> { asks_ninguno? && !asks_permits? }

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
    return PERMITS_LABEL if asks_ninguno?

    [ REQUEST_LABELS.fetch(requests.to_s), (PERMITS_LABEL.downcase if asks_permits?) ].compact.join(" y ")
  end

  def asks_document?
    asks_ambos? || asks_solo_documento?
  end

  def asks_portrait?
    asks_ambos? || asks_solo_foto?
  end

  def document_needed_for?(participant)
    asks_document? && (participant.nil? || participant.identity_document.blank?)
  end

  def identity_needed_for?(participant)
    asks_solo_documento? ? document_needed_for?(participant) : !asks_ninguno?
  end

  def permits_needed_for(participant)
    return [] unless asks_permits?

    participant ? participant.missing_permits : SignedPermits::KINDS.keys
  end

  def nothing_needed_for?(participant)
    !identity_needed_for?(participant) && permits_needed_for(participant).empty?
  end

  def place_label
    "#{ward_label} · #{Participant.stake_short_name(stake)}"
  end

  def jovenes
    Participant.jovenes.where(stake: stake, ward: ward).order(:first_name, :last_name)
  end

  def identity_approved_ids
    submissions.approved.left_joins(:portrait_attachment)
               .where("document_submissions.includes_document OR active_storage_attachments.id IS NOT NULL")
               .distinct.pluck(:participant_id).compact.to_set
  end

  def missing_parts_for(participant, identity_approved)
    parts = []
    if identity_needed_for?(participant) && !identity_approved.include?(participant.id)
      parts << (document_needed_for?(participant) ? "documento" : "foto")
    end
    parts + permits_needed_for(participant).map { |kind| SignedPermits::KINDS.fetch(kind)[:short] }
  end

  JOVEN_STATUS_LABELS = { listo: "Listo", revision: "En revisión", reenviar: "Volver a enviar", falta: "Falta", completo: "Ya está", asistencia: "Falta asistencia", no_asistira: "No asistirá" }.freeze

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
