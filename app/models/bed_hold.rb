class BedHold < ApplicationRecord
  UNNAMED = "Por confirmar"
  NAME_MAX = 80

  belongs_to :room

  enum :gender, { M: 0, H: 1 }, prefix: :for

  normalizes :name, :note, with: ->(value) { value.to_s.squish.presence }

  validates :name, presence: true, length: { maximum: NAME_MAX }
  validates :note, length: { maximum: NAME_MAX }

  scope :ordered, -> { order(:created_at, :id) }

  def self.candidates = Participant.where.not(rol: :joven).order(:first_name, :last_name)

  def self.by_room(rooms)
    where(room_id: rooms.map(&:id)).ordered.group_by(&:room_id)
  end

  def self.stand_ins(rooms)
    by_room(rooms.reject { |room| room.purpose_matrimonio_area? || room.purpose_fuera_de_uso? }).transform_values { |holds| holds.map(&:stand_in) }
  end

  def label = [ name, note ].compact.join(" · ")

  def stand_in
    Participant.new(id: id, first_name: name, last_name: "", gender: gender, rol: nil, held_bed: true).tap(&:readonly!)
  end

  def give_to!(person)
    transaction do
      room.lock!
      lock!
      room.purpose_auto! if room.purpose_matrimonio_area?
      person.lock!.update_columns(room: room.number, updated_at: Time.current)
      destroy!
    end
  end
end
