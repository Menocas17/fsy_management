class Meal < ApplicationRecord
  OPENS_BEFORE = 45.minutes
  CLOSES_AFTER = 90.minutes
  MAX_PLATES = 5000
  SIDES = { food: "Alimentación", hotel: "Hotel" }.freeze

  belongs_to :activity
  has_many :servings, class_name: "MealServing", dependent: :delete_all

  validates :planned, :prepared, :leftover, :served_by_hand,
            numericality: { only_integer: true, in: 0..MAX_PLATES, message: "debe ser un número entre 0 y #{MAX_PLATES}" }, allow_nil: true
  validates :planned_note, :closing_note, length: { maximum: 200 }
  normalizes :planned_note, :closing_note, with: ->(text) { text.squish.presence }

  before_save :clear_closing, if: -> { !new_record? && (changed & %w[prepared leftover served_by_hand]).any? }

  attr_writer :attendance

  def self.for(activity, attendance: MealAttendance.new)
    (activity.meal || activity.build_meal).tap { |meal| meal.attendance = attendance }
  end

  def self.for!(activity)
    create_or_find_by!(activity: activity)
  end

  def self.week
    attendance = MealAttendance.new
    Activity.category_comida.chronological.includes(:meal).map { |activity| self.for(activity, attendance: attendance) }
  end

  def self.trial?(at = Time.current)
    at.to_date < Rails.configuration.x.staff_start_on
  end

  def attendance = @attendance ||= MealAttendance.new
  def with_jovenes? = !activity.only_staff_eats?
  def computed = @computed ||= attendance.people(activity)
  def diets = @diets ||= attendance.diets(activity)
  def expected = planned || computed
  def confirmed? = confirmed_at.present?
  def outdated? = confirmed? && confirmed_for != computed
  def audience = with_jovenes? ? "Staff y jóvenes" : "Solo staff"

  def people
    with_jovenes? ? Participant.all : Participant.staff
  end

  def arrived
    @arrived ||= Checkin.joins(:participant).merge(people).count
  end

  def opens_at = activity.starts_at - OPENS_BEFORE
  def closes_at = activity.ends_at + CLOSES_AFTER
  def open?(at = Time.current) = self.class.trial?(at) || at.between?(opens_at, closes_at)
  def over?(at = Time.current) = at > closes_at
  def started?(at = Time.current) = at >= opens_at

  def plan!(number:, note:, by:, confirm:)
    assign_attributes(planned: number, planned_note: note, planned_by_name: by, planned_at: Time.current)
    if confirm
      assign_attributes(confirmed_at: Time.current, confirmed_by_name: by, confirmed_for: computed)
    elsif planned_changed?
      assign_attributes(confirmed_at: nil, confirmed_by_name: nil, confirmed_for: nil)
    end
    save!
  end

  def counted_servings = servings.where(trial: self.class.trial?)
  def plates_by_kind = @plates_by_kind ||= counted_servings.group(:kind).sum(:quantity)
  def scanned = plates_by_kind.values.sum
  def served = served_by_hand || (scanned if scanned.positive?)
  def figures? = prepared.present? && leftover.present? && served.present?
  def expected_leftover = (prepared - served if prepared && served)
  def gap = (prepared - served - leftover if figures?)

  def closed_by(side) = public_send("#{side}_closed_by_name")
  def closed_at(side) = public_send("#{side}_closed_at")
  def closed? = SIDES.keys.all? { |side| closed_at(side) }

  def close!(side, by:, note: nil)
    with_lock do
      self.closing_note = note if note
      if !started?
        errors.add(:base, "Se cierra cuando empiece la comida.")
      elsif !figures?
        errors.add(:base, "Faltan cifras: preparados, entregados y sobrantes.")
      elsif !gap.zero? && closing_note.blank?
        errors.add(:base, "No cuadra: anota por qué antes de cerrar.")
      end
      next false if errors.any?

      update("#{side}_closed_at" => Time.current, "#{side}_closed_by_name" => by)
    end
  end

  def servings_changed!
    @plates_by_kind = nil
    return if served_by_hand

    clear_closing
    save! if changed?
  end

  def broadcast_figures
    Turbo::StreamsChannel.broadcast_replace_later_to(self, :figures, target: "meal_figures", partial: "meals/figures", locals: { meal: self })
  end

  private
    def clear_closing
      SIDES.each_key { |side| assign_attributes("#{side}_closed_at" => nil, "#{side}_closed_by_name" => nil) }
    end
end
