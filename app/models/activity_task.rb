class ActivityTask < ApplicationRecord
  MAX_LENGTH = 160
  MAX_PER_ACTIVITY = 15

  belongs_to :activity
  has_many :checks, class_name: "TaskCheck", dependent: :delete_all

  default_scope { order(:position) }

  def self.for_day(day, participant)
    Activity.for_day(day).includes(:tasks).select { |activity| activity.for_role?(participant.rol) }.flat_map(&:tasks)
  end
end
