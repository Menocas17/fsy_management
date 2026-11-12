class Inventory < ApplicationRecord
  has_many :items, -> { order(:name) }, class_name: "InventoryItem", dependent: :destroy
  has_many :movements, through: :items

  # Iconos y colores compartidos con las categorías de gasto: ver Appearance.
  ICON_GROUPS = Appearance::ICON_GROUPS
  ICONS = Appearance::ICONS
  COLORS = Appearance::COLORS

  validates :name, presence: true, uniqueness: { case_sensitive: false }
  validates :code_prefix, presence: true, uniqueness: { case_sensitive: false },
                          format: { with: /\A[A-Z]{2,5}\z/, message: "usa de 2 a 5 letras mayúsculas" }
  validates :icon, inclusion: { in: ICONS.keys }
  validates :color, inclusion: { in: COLORS.keys }

  before_validation :derive_code_prefix, on: :create
  # Lo que enfermería dio en cada visita es una salida de estos artículos: borrar el inventario borraba de las
  # fichas clínicas qué medicamento se dio.
  before_destroy :keep_clinical_history, prepend: true

  scope :by_name, -> { order(:name) }
  # Los inventarios de enfermería: sus artículos son los medicamentos que se pueden dar desde la ficha clínica.
  scope :for_infirmary, -> { where(infirmary: true) }

  def low_stock_items
    items.select(&:low?)
  end

  def out_of_stock_items
    items.select(&:out?)
  end

  # El historial y el audit log piden un nombre legible.
  alias_attribute :to_s, :name

  private
    def keep_clinical_history
      return unless movements.where.not(infirmary_note_id: nil).exists?

      errors.add(:base, "tiene medicamentos anotados en fichas de enfermería: no se puede borrar")
      throw :abort
    end

    # "Medicinas" → MED; si ya existe, MEDI, MEDIC… hasta encontrar uno libre.
    def derive_code_prefix
      return if code_prefix.present?

      letters = name.to_s.unicode_normalize(:nfd).gsub(/[^A-Za-z]/, "").upcase
      return if letters.blank?

      candidate = letters.first(3)
      candidate = letters.first(candidate.length + 1) while Inventory.exists?(code_prefix: candidate) && candidate.length < 5
      self.code_prefix = candidate
    end
end
