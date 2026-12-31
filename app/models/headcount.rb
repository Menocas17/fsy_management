class Headcount < ApplicationRecord
  OPENS_BEFORE = 30.minutes
  CLOSES_AFTER = 1.hour

  belongs_to :activity
  belongs_to :company

  after_commit -> { broadcast_refresh_later_to "headcounts" }

  def self.enabled? = Rails.configuration.x.headcounts

  # Antes del FSY se puede probar; lo que se probó no cuenta el día de la actividad.
  def self.testing?
    Date.current < Activity.event_days.first
  end

  def self.window(activity)
    return :prueba if testing?
    return :por_venir if Time.current < activity.starts_at - OPENS_BEFORE

    Time.current > activity.ends_at + CLOSES_AFTER ? :cerrada : :abierta
  end

  def self.open?(activity)
    window(activity).in?(%i[prueba abierta])
  end

  def self.counted(activity)
    counts = where(activity: activity)
    testing? ? counts : counts.where(taken_at: (activity.starts_at - OPENS_BEFORE)..)
  end

  def self.take!(activity, company, missing:, by:)
    transaction do
      company.lock!
      previous = counted(activity).find_by(company: company)
      count = find_or_initialize_by(activity: activity, company: company)
      jovenes = company.participants.coming.where(id: missing).order(:first_name, :last_name).to_a
      count.update!(missing_ids: jovenes.map(&:id), taken_by_name: by, taken_at: Time.current)
      HeadcountNotifier.missing(count, jovenes) if (jovenes.map(&:id) - previous&.missing_ids.to_a).any? && !testing?
      count
    end
  end
end
