class LogisticsArea < ApplicationRecord
  has_many :members, class_name: "Participant", dependent: :nullify
  has_many :expenses, dependent: :restrict_with_error

  FLAGS = {
    checkin: [ "Registro", "Escanea llegadas y capacitaciones, y anula registros." ],
    finance: [ "Finanzas", "Presenta gastos y los consolida con su factura; no los aprueba (eso es de la dirección)." ],
    food: [ "Alimentación", "Decide cuántos platos se esperan, escanea las comidas y las cierra con el hotel." ],
    nursing: [ "Enfermería", "Ingresa y da de alta jóvenes en enfermería y escribe su ficha clínica." ]
  }.freeze

  MENU_BUTTONS = { "inventario" => "Inventario", "companias" => "Compañías", "jovenes" => "Jóvenes", "comidas" => "Comidas", "dietas" => "Dietas",
                   "videos" => "Videos", "mapa" => "Mapa del hotel" }.freeze

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :menu_button, inclusion: { in: MENU_BUTTONS.keys }, allow_nil: true

  normalizes :name, with: ->(name) { name.squish }
  normalizes :menu_button, with: ->(button) { button.presence }

  scope :alphabetical, -> { order(:name) }

  def flags
    FLAGS.keys.select { |flag| public_send(flag) }
  end
end
