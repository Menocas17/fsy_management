class Room < ApplicationRecord
  belongs_to :hallway, touch: true
  has_many :bed_holds, -> { ordered }, dependent: :destroy

  enum :purpose, { auto: 0, direccion: 1, logistica: 2, coordinacion: 3, fuera_de_uso: 4, comite_logistica: 5, matrimonio_area: 6 }, prefix: true

  PURPOSE_LABELS = {
    "auto" => "Jóvenes o consejeros", "direccion" => "Matrimonio director", "logistica" => "Matrimonio de logística",
    "coordinacion" => "Coordinación y coord. auxiliares", "comite_logistica" => "Comité de logística",
    "matrimonio_area" => "Matrimonio área", "fuera_de_uso" => "Fuera de uso"
  }.freeze
  DEFAULT_CAPACITY = 4
  MAX_CAPACITY = 12
  NUMBER_MAX = 12

  validates :number, presence: true, length: { maximum: NUMBER_MAX }, uniqueness: true
  validates :capacity, numericality: { only_integer: true, in: 1..MAX_CAPACITY }
  normalizes :number, with: ->(value) { value.to_s.strip }

  after_update_commit :rename_in_fichas, if: :saved_change_to_number?

  def self.issues_for(people, room = nil, held: room ? room.bed_holds.size : 0)
    held = 0 if room&.purpose_matrimonio_area?
    jovenes = people.select(&:joven?)
    issues = []
    issues << "Jóvenes con adultos" if jovenes.any? && jovenes.size < people.size + held
    issues << "Un joven solo" if jovenes.size == 1
    issues << "Hombres y mujeres" if jovenes.map(&:gender).uniq.size > 1
    issues << "Más personas que camas" if room && people.size + held > room.capacity
    issues << "Fuera de uso, con gente" if room&.purpose_fuera_de_uso? && (people.any? || held.positive?)
    issues << "Apartado para el área, con gente" if room&.purpose_matrimonio_area? && people.any?
    issues
  end

  def held_beds = purpose_matrimonio_area? ? 0 : bed_holds.size

  def purpose_label
    PURPOSE_LABELS.fetch(purpose)
  end

  def bed_for?(person, sleeping)
    sleeping += bed_holds.map { |hold| [ hold.gender || person.gender, nil ] }
    return false if sleeping.size >= capacity || (hallway.gender && hallway.gender != person.gender)
    return !person.joven? if sleeping.empty?

    sleeping.all? { |gender, rol| gender == person.gender && (rol == "joven") == person.joven? }
  end

  def occupants
    Participant.where(room: number)
  end

  def to_param
    number
  end

  private
    def rename_in_fichas
      Participant.where(room: number_before_last_save).update_all(room: number, updated_at: Time.current)
      Participant.unscoped.where(left_room: number_before_last_save).update_all(left_room: number)
    end
end
