class DocumentTracking
  PARTS = {
    "identity" => "Identificación",
    "registration_form" => "Formulario",
    "authorization" => "Autorización",
    "attendance" => "Asistencia"
  }.freeze

  module Progress
    def parts_total = total * PARTS.size
    def parts_done = PARTS.keys.sum { |part| count(part) }
    def percent = total.zero? ? 0 : parts_done * 100 / parts_total
  end

  Ward = Struct.new(:stake, :ward, :leader, :jovenes, :missing, :in_review, keyword_init: true) do
    include Progress

    def label = Participant.ward_label(ward)
    def total = jovenes.size
    def count(part) = jovenes.count { |joven| missing.fetch(joven.id).exclude?(part) }
    def pending_jovenes = jovenes.reject { |joven| missing.fetch(joven.id).empty? }
    def pending = pending_jovenes.size
    def complete = total - pending
  end

  Summary = Struct.new(:stake, :total, :identity, :registration_form, :authorization, :attendance, :complete, keyword_init: true) do
    include Progress

    def label = Participant.stake_short_name(stake)
    def pending = total - complete
    def count(part) = public_send(part)
  end

  def self.summaries(stakes = Participant.stakes.keys)
    jovenes = Participant.jovenes.where(stake: stakes)
    identity = with_identity(jovenes)
    form = jovenes.where(id: attached("signed_registration_form"))
    authorization = jovenes.where(id: attached("signed_authorization"))
    attendance = jovenes.event_attendance_confirmada
    complete = complete_jovenes(jovenes)
    counts = { total: jovenes, identity: identity, registration_form: form, authorization: authorization, attendance: attendance,
               complete: complete }
               .transform_values { |scope| scope.group(:stake).count }
    stakes.map do |stake|
      Summary.new(stake: stake, **counts.transform_values { |by_stake| by_stake[stake].to_i })
    end
  end

  def self.complete_jovenes(jovenes)
    with_identity(jovenes).where(id: attached("signed_registration_form"))
                          .where(id: attached("signed_authorization"))
                          .where(event_attendance: :confirmada)
  end

  def self.with_identity(jovenes)
    jovenes.where.not(identity_document: [ nil, "" ]).or(jovenes.where(id: attached("identity_document_photo")))
  end

  def self.ward_counts
    jovenes = Participant.jovenes.where.not(ward: nil)
    complete = complete_jovenes(jovenes).group(:stake, :ward).count
    jovenes.group(:stake, :ward).count.to_h { |key, total| [ key, [ total, complete[key].to_i ] ] }
  end

  def self.attached(name)
    ActiveStorage::Attachment.where(record_type: "Participant", name: name).select(:record_id)
  end

  def initialize(stake)
    @stake = stake.to_s
  end

  def wards
    jovenes = Participant.jovenes.where(stake: @stake).order(:first_name, :last_name)
                         .with_attached_identity_document_photo
                         .with_attached_signed_registration_form.with_attached_signed_authorization.to_a
    in_review = self.class.parts_in_review(jovenes.map(&:id))
    by_ward = jovenes.group_by(&:ward)
    leaders = self.class.leaders(@stake)
    wards = Participant::WARDS_BY_STAKE.fetch(@stake, []) | by_ward.keys.compact
    rows = wards.map do |ward|
      list = by_ward.fetch(ward, [])
      Ward.new(stake: @stake, ward: ward, leader: leaders[ward], jovenes: list,
               missing: list.to_h { |joven| [ joven.id, self.class.missing_parts(joven) ] }, in_review: in_review)
    end
    rows << Ward.new(stake: @stake, ward: nil, leader: nil, jovenes: by_ward[nil], in_review: in_review,
                     missing: by_ward[nil].to_h { |joven| [ joven.id, self.class.missing_parts(joven) ] }) if by_ward[nil]
    rows.sort_by { |row| [ row.ward.nil? ? 1 : 0, -row.pending, row.label.to_s ] }
  end

  def self.status_for(joven)
    missing = missing_parts(joven)
    in_review = parts_in_review([ joven.id ])[joven.id]
    PARTS.keys.index_with do |part|
      if missing.exclude?(part) then :ok
      elsif part == "attendance" && joven.event_attendance_no_asistira? then :declined
      elsif in_review.include?(part) then :review
      else :missing
      end
    end
  end

  def self.leaders(stake)
    from_links = BishopLink.where(stake: stake).where.not(bishop_name: [ nil, "" ]).order(:created_at).pluck(:ward, :bishop_name).to_h
    bishop = Arel.sql("contact_info->>'bishop_name'")
    from_fichas = Participant.jovenes.where(stake: stake).where("coalesce(#{bishop}, '') <> ''").group(:ward, bishop).count
                             .group_by { |(ward, _), _| ward }
                             .transform_values { |pairs| pairs.max_by { |_, count| count }.first.last }
    from_fichas.merge(from_links)
  end

  def self.missing_parts(joven)
    parts = []
    parts << "identity" if joven.identity_document.blank? && !joven.identity_document_photo.attached?
    parts << "registration_form" unless joven.signed_registration_form.attached?
    parts << "authorization" unless joven.signed_authorization.attached?
    parts << "attendance" unless joven.event_attendance_confirmada?
    parts
  end

  def self.parts_in_review(ids)
    DocumentSubmission.pending.where(participant_id: ids)
                      .with_attached_registration_form.with_attached_authorization
                      .each_with_object(Hash.new { |hash, key| hash[key] = Set.new }) do |submission, parts|
      parts[submission.participant_id] << "identity" if submission.includes_document?
      submission.permit_attachments.each_key { |kind| parts[submission.participant_id] << kind }
    end
  end
end
