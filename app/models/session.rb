class Session < ApplicationRecord
  belongs_to :user

  IDLE_LIMIT = 30.days
  MAX_AGE = 90.days
  SEEN_EVERY = 5.minutes
  ONLINE_WINDOW = 15.minutes

  scope :recent_first, -> { order(updated_at: :desc) }
  scope :online, -> { where(updated_at: ONLINE_WINDOW.ago..) }

  def expired?
    updated_at < IDLE_LIMIT.ago || created_at < MAX_AGE.ago
  end

  def online?
    updated_at >= ONLINE_WINDOW.ago
  end

  def seen!
    touch if updated_at < SEEN_EVERY.ago
  end

  def device_label
    DeviceLabel.for(user_agent)
  end
end
