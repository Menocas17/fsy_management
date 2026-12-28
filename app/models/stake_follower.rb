class StakeFollower < ApplicationRecord
  belongs_to :participant
  enum :stake, Participant.stakes, validate: true

  validates :participant_id, uniqueness: { scope: :stake }
  validate :participant_can_follow

  def self.candidates
    checkin = User.where(checkin_access_granted: true).select(:participant_id)
    Participant.where(rol: :auxiliar)
               .or(Participant.where(id: checkin))
               .or(Participant.where(rol: :logistica, logistics_area_id: LogisticsArea.where(checkin: true).select(:id)))
               .order(:first_name, :last_name)
  end

  private
    def participant_can_follow
      errors.add(:participant, "tiene que ser coordinador auxiliar o de registro") unless participant && self.class.candidates.exists?(participant.id)
    end
end
