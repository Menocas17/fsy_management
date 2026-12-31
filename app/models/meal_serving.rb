class MealServing < ApplicationRecord
  MAX_GUESTS = 100
  KIND_LABELS = { "plate" => "Plato", "repeat" => "Repitió", "to_go" => "Para llevar", "guest" => "Sin ficha", "duplicate" => "Posible repetido" }.freeze

  belongs_to :meal
  belongs_to :participant, optional: true
  belongs_to :recorded_by, class_name: "Participant", optional: true

  enum :kind, { plate: 0, repeat: 1, to_go: 2, guest: 3, duplicate: 4 }

  validates :quantity, numericality: { only_integer: true, in: 1..MAX_GUESTS }
  validates :note, presence: true, length: { maximum: 200 }, if: :guest?
  normalizes :note, with: ->(text) { text.squish.presence }

  scope :recent, -> { order(recorded_at: :desc, created_at: :desc) }
  scope :first_plates, -> { where(kind: %i[plate to_go]) }

  def self.register(meal:, kind:, client_token:, recorded_at:, recorded_by:, recorded_by_name:, participant: nil, quantity: 1, note: nil)
    existing = find_by(client_token: client_token)
    return existing if existing

    serving = new(meal: meal, participant: participant, kind: kind, quantity: quantity, note: note, trial: Meal.trial?(recorded_at),
                  client_token: client_token, recorded_at: recorded_at, recorded_by: recorded_by, recorded_by_name: recorded_by_name)
    serving.kind = :plate if serving.repeat? && !serving.had_first_plate?
    serving.save_once
  end

  def save_once
    transaction(requires_new: true) { save! }
    self
  rescue ActiveRecord::RecordNotUnique
    return self.class.find_by!(client_token: client_token) if self.class.exists?(client_token: client_token)

    self.kind = :duplicate
    save!
    self
  end

  # Si se anula el primer plato y otro teléfono también lo había dado, ese pasa a ser el primero.
  def void!
    transaction do
      destroy!
      siblings.duplicate.order(:recorded_at).first&.update!(kind: :plate) if plate? || to_go?
    end
  end

  def had_first_plate? = siblings.first_plates.exists?
  def person_name = participant&.full_name || (guest? ? "Plato sin ficha" : "Ficha borrada")

  private
    def siblings = self.class.where(meal_id: meal_id, participant_id: participant_id, trial: trial)
end
