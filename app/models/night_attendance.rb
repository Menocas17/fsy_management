class NightAttendance < ApplicationRecord
  NIGHT_ENDS_AT = 6
  GENDER_LABELS = { "H" => "Hombres", "M" => "Mujeres" }.freeze

  belongs_to :company
  belongs_to :taken_by, class_name: "Participant", optional: true
  has_many :marks, -> { where(participant_id: Participant.select(:id)) }, class_name: "NightAttendanceMark", dependent: :delete_all, autosave: true

  enum :gender, { M: 0, H: 1 }

  validates :night_on, :taken_by_name, :confirmed_at, presence: true
  validates :gender, uniqueness: { scope: %i[company_id night_on] }

  after_commit -> { broadcast_refresh_later_to "night_attendance" }

  def self.current_night(time = Time.current)
    (time - NIGHT_ENDS_AT.hours).to_date
  end

  def self.event_nights
    config = Rails.configuration.x
    (config.event_start_on...config.event_end_on).to_a
  end

  def self.testing?(time = Time.current)
    current_night(time) < Rails.configuration.x.event_start_on
  end

  def self.panel_nights(time = Time.current)
    testing?(time) ? [ current_night(time), *event_nights ] : event_nights
  end

  def self.default_night(time = Time.current)
    nights = panel_nights(time)
    tonight = current_night(time)
    nights.include?(tonight) ? tonight : (nights.select { |night| night <= tonight }.last || nights.first)
  end

  def self.window(night, time = Time.current)
    tonight = current_night(time)
    return :abierta if night == tonight

    night < tonight ? :cerrada : :por_venir
  end

  def self.gender_label(gender)
    GENDER_LABELS.fetch(gender.to_s)
  end

  def self.expected(company, gender)
    company.participants.where(gender: gender).order(:first_name, :last_name)
  end

  def self.status_for(attendance, expected_ids)
    return :pendiente if attendance.nil?

    attendance.missing_ids(expected_ids).any? ? :ausentes : :completa
  end

  MODIFICATION_REASON_MAX = 300

  def record(entries, taken_by:)
    expected = self.class.expected(company, gender).to_a
    @unchanged = false

    expected.each do |joven|
      entry = entries.to_h.with_indifferent_access[joven.id] || {}
      mark = marks.find { |m| m.participant_id == joven.id } || marks.build(participant: joven)
      mark.assign_attributes(status: entry[:status].presence, absence_reason: entry[:absence_reason].presence,
                             absence_detail: entry[:absence_detail].to_s.strip.presence)
      mark.absence_reason = mark.absence_detail = nil if mark.presente?
      mark.absence_detail = nil if mark.enfermeria?
    end

    if persisted? && marks.none? { |mark| mark.new_record? || mark.changed? }
      @unchanged = true
      return true
    end

    self.taken_by = taken_by
    self.taken_by_name = taken_by&.full_name || "Administrador del sistema"
    self.confirmed_at = Time.current

    unmarked = marks.reject { |m| m.status.present? }
    if unmarked.any?
      errors.add(:base, "Falta marcar a #{unmarked.map { |m| m.participant.full_name }.to_sentence(two_words_connector: " y ", last_word_connector: " y ")}")
      return false
    end
    invalid = marks.reject(&:valid?)
    if invalid.any?
      invalid.each { |m| errors.add(:base, "#{m.participant.full_name}: #{m.errors.messages.values.flatten.first}") }
      return false
    end
    save
  end

  def unchanged?
    @unchanged == true
  end

  def tally
    absent = marks.count(&:ausente?)
    present = marks.size - absent
    [ "#{present} #{present == 1 ? "presente" : "presentes"}", "#{absent} #{absent == 1 ? "ausente" : "ausentes"}" ].join(" y ")
  end

  def missing_ids(expected_ids)
    present = marks.select(&:presente?).map(&:participant_id)
    expected_ids - present
  end

  def mark_for(participant)
    marks.find { |mark| mark.participant_id == participant.id }
  end

  def gender_label
    self.class.gender_label(gender)
  end

  def label
    "#{company.name} (#{gender_label.downcase})"
  end
end
