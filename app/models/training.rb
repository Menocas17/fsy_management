class Training < ApplicationRecord
  has_many :attendances, class_name: "TrainingAttendance", dependent: :destroy
  has_many :participants, through: :attendances

  validates :name, presence: true
  validates :held_on, presence: true, uniqueness: { message: "ya hay una capacitación ese día" }

  scope :chronological, -> { order(:held_on) }
  scope :upcoming, -> { where(held_on: Date.current..).chronological }
  scope :past, -> { where(held_on: ...Date.current).order(held_on: :desc) }

  ROLE_GROUPS = {
    "Consejeros" => %w[consejero consejero_asistente],
    "Coordinadores auxiliares" => %w[auxiliar],
    "Logística" => %w[logistica director_logistica],
    "Dirección y coordinación" => %w[director coordinador]
  }.freeze

  def self.expected
    Participant.staff
  end

  def expected_count
    @expected_count ||= self.class.expected.count
  end

  def attended_count
    @attended_count ||= attendances.joins(:participant).count
  end

  def attendance_rate
    return 0 if expected_count.zero?

    (attended_count * 100.0 / expected_count).round
  end

  def today?
    held_on == Date.current
  end

  def past?
    held_on < Date.current
  end

  def days_away
    (held_on - Date.current).to_i
  end

  def absentees
    self.class.expected.where.not(id: attendances.select(:participant_id)).order(:first_name, :last_name)
  end

  def pending?
    !past?
  end

  def role_breakdown
    present = attendances.joins(:participant).group("participants.rol").count
    expected = self.class.expected.group(:rol).count

    ROLE_GROUPS.filter_map do |label, roles|
      total = roles.sum { |role| expected[role].to_i }
      next if total.zero?

      [ label, { attended: roles.sum { |role| present[role].to_i }, expected: total } ]
    end.to_h
  end

  PROGRESS_GROUPS = [ "Consejeros", "Logística" ].freeze

  def progress
    present_ids = attendances.joins(:participant).pluck(:participant_id).to_set
    people = self.class.expected.where(rol: PROGRESS_GROUPS.flat_map { ROLE_GROUPS.fetch(_1) })
                                .order(:first_name, :last_name).select(:id, :first_name, :last_name, :rol).to_a

    PROGRESS_GROUPS.filter_map do |label|
      group = people.select { |person| ROLE_GROUPS.fetch(label).include?(person.rol) }
      next if group.empty?

      attended = group.count { |person| present_ids.include?(person.id) }
      { label: label, attended: attended, expected: group.size, percent: (attended * 100.0 / group.size).floor,
        missing: group.reject { |person| present_ids.include?(person.id) }.map(&:full_name) }
    end
  end

  def scan_window
    ScanWindow.for(self)
  end

  def attended?(participant)
    attendances.exists?(participant: participant)
  end

  def label
    "#{name} · #{SpanishDates.long(held_on)}"
  end

  alias_attribute :to_s, :name
end
