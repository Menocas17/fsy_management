class BishopLink < ApplicationRecord
  has_many :submissions, class_name: "DocumentSubmission", dependent: :destroy

  has_secure_token :token, length: 36

  enum :stake, Participant.stakes, prefix: true, validate: true
  enum :ward, Participant.wards, prefix: true, validate: true

  enum :requests, { ambos: 0, solo_foto: 1, solo_documento: 2, ninguno: 3, solo_asistencia: 4 }, prefix: :asks, validate: true
  REQUEST_LABELS = { "ambos" => "Documento y foto del joven", "solo_documento" => "Solo el documento", "solo_foto" => "Solo la foto del joven",
                     "ninguno" => "Solo los permisos firmados", "solo_asistencia" => "Solo la asistencia" }.freeze

  before_validation -> { self.stake = Participant::WARDS_BY_STAKE.find { |_, wards| wards.include?(ward) }&.first if ward.present? && Participant.wards.key?(ward.to_s) }

  before_validation -> { self.asks_permits = asks_ninguno? unless permits_optional? }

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
    label = REQUEST_LABELS.fetch(requests.to_s)
    return label unless permits_optional? && asks_permits?

    asks_ambos? ? "Documento, foto del joven y permisos firmados" : "#{label.delete_prefix("Solo ").upcase_first} y los permisos firmados"
  end

  def permits_optional?
    !asks_ninguno? && !asks_solo_asistencia?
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
    asks_portrait? || document_needed_for?(participant)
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

  JOVEN_PARTS = {
    "document" => { label: "Identificación", chip: "Identificación", short: "documento" },
    "portrait" => { label: "Foto del joven", chip: "Foto", short: "foto" },
    "registration_form" => { label: "Formulario de inscripción", chip: "Inscripción", short: "formulario" },
    "authorization" => { label: "Autorización", chip: "Autorización", short: "autorización" }
  }.freeze
  MISSING_STATES = %i[falta reenviar].freeze

  def joven_parts(jovenes)
    sent = submissions.where(participant_id: jovenes.map(&:id)).with_attached_portrait.with_attached_registration_form.with_attached_authorization
                      .group_by(&:participant_id)
    jovenes.to_h { |joven| [ joven.id, parts_for(joven, sent.fetch(joven.id, [])) ] }
  end

  JOVEN_STATUS_LABELS = { listo: "Listo", revision: "En revisión", reenviar: "Volver a enviar", falta: "Falta", completo: "Ya está", asistencia: "Falta asistencia", asistira: "Asistirá", no_asistira: "No asistirá" }.freeze

  def typed_submissions_count
    submissions.where(participant_id: nil).where.not(status: :discarded).count
  end

  private
    def parts_for(joven, sent)
      parts = {}
      identity = sent_state(sent, "identity")
      needs_document = document_needed_for?(joven)
      parts["document"] = needs_document ? identity || :falta : :listo if asks_document?
      if asks_portrait? && !needs_document
        without_portrait = identity.in?(%i[revision listo]) && sent.none? { |submission| !submission.discarded? && submission.portrait.attached? }
        parts["portrait"] = identity || :falta unless without_portrait
      end
      return parts unless asks_permits?

      needed = permits_needed_for(joven)
      SignedPermits::KINDS.each_key do |kind|
        state = sent_state(sent, kind)
        parts[kind] = needed.exclude?(kind) ? :listo : state.in?(%i[revision reenviar]) ? state : :falta
      end
      parts
    end

    def sent_state(sent, part)
      statuses = sent.select { |submission| submission.parts.include?(part) }.map(&:status)
      if statuses.include?("pending") then :revision
      elsif statuses.include?("approved") then :listo
      elsif statuses.any? then :reenviar
      end
    end

    def ward_in_stake
      return if stake.blank? || ward.blank?

      errors.add(:ward, "no es de esa estaca") unless Participant::WARDS_BY_STAKE.fetch(stake, []).include?(ward)
    end
end
