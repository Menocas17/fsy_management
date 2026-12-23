class LogisticsArea < ApplicationRecord
  has_many :members, class_name: "Participant", dependent: :nullify
  has_many :expenses, dependent: :restrict_with_error

  FLAGS = {
    checkin: [ "Registro", "Escanea llegadas y capacitaciones, y anula registros." ],
    finance: [ "Finanzas", "Presenta gastos y los consolida con su factura; no los aprueba (eso es de la dirección)." ],
    food: [ "Alimentación", "Acceso al módulo de alimentación (próximamente)." ],
    nursing: [ "Enfermería", "Ingresa y da de alta jóvenes en enfermería y escribe su ficha clínica." ]
  }.freeze

  validates :name, presence: true, uniqueness: { case_sensitive: false }

  normalizes :name, with: ->(name) { name.squish }

  scope :alphabetical, -> { order(:name) }

  def flags
    FLAGS.keys.select { |flag| public_send(flag) }
  end
end
