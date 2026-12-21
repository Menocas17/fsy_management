class AuxiliarCompany < ApplicationRecord
  has_many :companies, dependent: :nullify
  has_many :memberships, as: :associable, dependent: :destroy
  has_many :auxiliars,  -> { where(rol: :auxiliar) },   through: :memberships, source: :participant
  # Los consejeros asistentes de la rama (1 hombre y 1 mujer): cubren donde falte un consejero en sus compañías.
  has_many :assistant_counselors, -> { where(rol: :consejero_asistente) }, through: :memberships, source: :participant
  # Counselors are staffed per company, so an auxiliary company sees the counselors and jóvenes of its companies.
  has_many :counselors, through: :companies
  has_many :jovenes, through: :companies, source: :participants

  validates :name, presence: { message: "no puede estar en blanco" },
                   uniqueness: { case_sensitive: false, message: "ya lo tiene otra compañía auxiliar" }

  # Su dirección: /companias-auxiliares/auxiliar-alfa, por su nombre (como Company#to_param, solo para quien puede
  # ver las compañías; si no, el id).
  def to_param
    return super unless name.present? && Company.readable_params?

    name.parameterize
  end

  def self.from_param(param)
    param = param.to_s
    return find(param) if param.match?(Company::UUID)
    raise ActiveRecord::RecordNotFound, "Couldn't find AuxiliarCompany with '#{param}'" unless Company.readable_params?

    all.find { |auxiliar| auxiliar.name.parameterize == param } || raise(ActiveRecord::RecordNotFound, "Couldn't find AuxiliarCompany with '#{param}'")
  end

  # Los dos coordinadores cuidan de todas las compañías auxiliares: no se eligen por rama.
  scope :coordinated_by, ->(participant) { participant&.coordinador? ? all : none }
  scope :for_coordinator, ->(participant) { coordinated_by(participant).includes(memberships: :participant) }
  scope :with_staff, -> { includes(:auxiliars, :assistant_counselors, companies: :counselors) }

  # En el orden de sus compañías (la de la compañía 1 primero) y, sin compañías, por nombre al final. Devuelve un
  # arreglo: hace falta tener cargadas las compañías (includes(:companies)).
  def self.in_company_order(scope = all)
    scope.sort_by { |auxiliar_company| [ auxiliar_company.first_company_number || Float::INFINITY, auxiliar_company.name ] }
  end

  # Él primero y luego ella, como en el resto de la app.
  def coordinators
    @coordinators ||= Participant.coordinador.order(gender: :desc, first_name: :asc).to_a
  end

  def coordinator_name
    coordinators.map(&:full_name).to_sentence(two_words_connector: " y ", last_word_connector: " y ").presence || "Sin coordinador"
  end

  # "Auxiliar Gamma" → "G", used for its badge.
  def initial
    name.to_s.delete_prefix("Auxiliar ").strip.first.to_s.upcase.presence || "A"
  end

  def first_company_number
    companies.map(&:number).compact.min
  end

  # "1–5" for consecutive numbers, otherwise a plain list.
  def company_numbers_label
    numbers = companies.map(&:number).compact.sort
    return if numbers.empty?

    consecutive = numbers.size > 1 && numbers.each_cons(2).all? { |previous, current| current == previous + 1 }
    consecutive ? "#{numbers.first}–#{numbers.last}" : numbers.join(", ")
  end

  # Completa solo con todo el 1H/1M asignado: sus coordinadores auxiliares, sus consejeros asistentes y los
  # consejeros de cada una de sus compañías. Si falta alguien, dice lo primero que falta.
  def staff_status
    if auxiliars.empty? then :no_auxiliars
    elsif !both_genders?(auxiliars) then :missing_auxiliar
    elsif !both_genders?(assistant_counselors) then :missing_assistant
    elsif companies.empty? then :no_companies
    elsif !companies.all? { |company| both_genders?(company.counselors) } then :missing_counselors
    else :complete
    end
  end

  def staff_complete?
    staff_status == :complete
  end

  def auxiliar_count
    auxiliars.count
  end

  def counselor_count
    counselors.count
  end

  private
    def both_genders?(people)
      (%w[H M] - people.map(&:gender)).empty?
    end
end
