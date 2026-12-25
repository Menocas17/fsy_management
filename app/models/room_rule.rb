class RoomRule < ApplicationRecord
  NEAR_DISTANCE = 120
  LAST_NUMBER_KEY = "reglas_cuartos_ultimo_numero"
  NEAR_IN_HALLWAY = 3
  KIND_LABELS = { "separados" => "No pueden quedar juntos", "cerca" => "Deben quedar cerca", "juntos" => "Deben compartir cuarto" }.freeze
  KIND_LOOKS = { "separados" => [ "user-x", :rose ], "cerca" => [ "map-pin", :blue ], "juntos" => [ "users", :green ] }.freeze

  belongs_to :participant
  belongs_to :other, class_name: "Participant"

  enum :kind, { separados: 0, cerca: 1, juntos: 2 }

  validates :kind, presence: true
  before_validation :assign_number, on: :create
  validate :two_different_people
  validate :same_gender_to_share
  validate :not_repeated

  scope :ordered, -> { order(:number) }

  def self.for_planning(people_ids)
    joins(:participant, :other).where(participant_id: people_ids, other_id: people_ids).to_a
  end

  def self.near?(room_a, room_b)
    return false if room_a.blank? || room_b.blank?
    return true if room_a.to_s == room_b.to_s

    map = HotelMap.current
    a, b = map.room(room_a), map.room(room_b)
    return Math.hypot(a.x - b.x, a.y - b.y) <= NEAR_DISTANCE if a && b

    rooms = Room.where(number: [ room_a.to_s, room_b.to_s ]).index_by(&:number)
    first, second = rooms[room_a.to_s], rooms[room_b.to_s]
    first && second && first.hallway_id == second.hallway_id && (first.position.to_i - second.position.to_i).abs <= NEAR_IN_HALLWAY
  end

  def self.met?(kind, room_a, room_b)
    case kind.to_s
    when "separados" then room_a.blank? || room_b.blank? || room_a.to_s != room_b.to_s
    when "juntos" then room_a.present? && room_a.to_s == room_b.to_s
    when "cerca" then near?(room_a, room_b)
    end
  end

  def people = [ participant, other ]

  def kind_label = KIND_LABELS.fetch(kind)

  def sentence
    case kind
    when "separados" then "#{participant.full_name} y #{other.full_name} no pueden quedar en el mismo cuarto"
    when "juntos" then "#{participant.full_name} y #{other.full_name} deben compartir cuarto"
    when "cerca" then "#{participant.full_name} debe quedar cerca de #{other.full_name}"
    end
  end

  def status
    return :sin_cuarto if participant.room.blank? || other.room.blank?

    self.class.met?(kind, participant.room, other.room) ? :cumple : :no_cumple
  end

  private
    def assign_number
      return if number

      setting = AppSetting.find_or_create_by!(key: LAST_NUMBER_KEY) { |row| row.value = "0" }
      setting.with_lock do
        self.number = [ setting.value.to_i, self.class.maximum(:number).to_i ].max + 1
        setting.update!(value: number.to_s)
      end
    end

    def two_different_people
      errors.add(:other, "tiene que ser otra persona") if participant_id.present? && participant_id == other_id
    end

    def same_gender_to_share
      return unless juntos? && participant && other

      if participant.gender.blank? || participant.gender != other.gender
        errors.add(:kind, "«compartir cuarto» solo es posible entre dos personas del mismo género")
      elsif participant.joven? != other.joven?
        errors.add(:kind, "«compartir cuarto» solo es posible entre dos jóvenes o entre dos del staff")
      end
    end

    def not_repeated
      return unless participant_id && other_id && kind

      pair = self.class.where(participant_id: [ participant_id, other_id ], other_id: [ participant_id, other_id ]).where.not(id: id)
      errors.add(:base, "Esa regla ya existe") if pair.where(kind: kind).exists?
      opposite = { "separados" => "juntos", "juntos" => "separados" }[kind]
      clash = opposite && pair.find_by(kind: opposite)
      errors.add(:base, "Contradice la regla n.º #{clash.number}") if clash
    end
end
