class Company < ApplicationRecord
  def initials
    number ? "C#{number}" : name.to_s.first.to_s.upcase.presence || "C"
  end

  DINING_HALL_LABELS = { "salon_nicaragua" => "Salón Nicaragua", "salon_las_americas" => "Salón Las Américas" }.freeze

  belongs_to :auxiliar_company, optional: true

  has_many :memberships, as: :associable, dependent: :destroy
  has_many :counselors,   -> { where(rol: :consejero) },  through: :memberships, source: :participant
  has_many :auxiliars,    -> { where(rol: :auxiliar) },   through: :memberships, source: :participant
  has_many :participants, -> { where(rol: :joven) }, class_name: "Participant"
  has_many :members, class_name: "Participant", dependent: :nullify
  has_many :night_attendances, dependent: :delete_all

  enum :dining_hall, { salon_nicaragua: 0, salon_las_americas: 1 }, validate: { allow_nil: true, message: "no es un comedor válido" }

  before_validation :name_from_number

  validates :name, presence: { message: "no puede estar en blanco" }
  validates :number, numericality: { only_integer: true, greater_than: 0, message: "debe ser un número entero mayor que 0" },
                     uniqueness: { message: "ya está en uso por otra compañía" }, allow_nil: true
  validates :nickname, length: { maximum: 60, message: "no puede tener más de 60 caracteres" }

  scope :with_staff, -> { includes(:counselors, :auxiliars, :participants, :auxiliar_company) }

  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  def to_param
    return super unless number && self.class.readable_params?

    [ number, nickname.to_s.parameterize.presence ].compact.join("-")
  end

  def self.readable_params?
    user = Current.user
    user.present? && !user.company_hidden? && !user.company_coming_soon?
  end

  # Quien no ve el número solo entra por id: si no, podría probar /companias/1, /2… hasta dar con la suya.
  def self.from_param(param)
    param = param.to_s
    return find(param) if param.match?(UUID)
    raise ActiveRecord::RecordNotFound, "Couldn't find Company with '#{param}'" unless readable_params?

    find_by!(number: param[/\A\d+/] || raise(ActiveRecord::RecordNotFound, "Couldn't find Company with '#{param}'"))
  end
  scope :by_number, -> { order(:number, :name) }

  def self.search(query)
    term = query.to_s.strip
    return all if term.blank?
    return where(number: term.to_i) if term.match?(/\A\d+\z/)

    like = "%#{sanitize_sql_like(term)}%"
    counselor_company_ids = Membership.joins(:participant)
                                      .where(associable_type: "Company", role: :consejero)
                                      .where("CONCAT_WS(' ', participants.first_name, participants.last_name) ILIKE ?", like)
                                      .select(:associable_id)
    where("companies.name ILIKE :like OR companies.nickname ILIKE :like", like: like).or(where(id: counselor_company_ids))
  end

  def self.jovenes_counts
    Participant.joven.where.not(company_id: nil).group(:company_id).count
  end

  def self.jovenes_by_dining_hall
    Participant.joven.joins(:company).group("companies.dining_hall").count.transform_keys do |value|
      key = value.is_a?(Integer) ? dining_halls.key(value) : value
      DINING_HALL_LABELS[key] || "Sin salón asignado"
    end
  end

  def self.room_counts
    Participant.joven.where.not(company_id: nil).where.not(room: [ nil, "" ]).group(:company_id).distinct.count(:room)
  end

  def dining_hall_label
    DINING_HALL_LABELS[dining_hall]
  end

  def counselors_in_order
    counselors.sort_by { |counselor| counselor.gender == "H" ? 0 : 1 }
  end

  def counselor_names
    counselors_in_order.map(&:full_name)
              .to_sentence(two_words_connector: " y ", last_word_connector: " y ")
  end

  def self.grid_version
    connection.select_rows(<<~SQL).first.join("/")
      SELECT (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM companies),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM auxiliar_companies),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(memberships.updated_at)::text, '') || '-' || COALESCE(MAX(participants.updated_at)::text, '')
                FROM memberships JOIN participants ON participants.id = memberships.participant_id
               WHERE memberships.associable_type = 'Company')
    SQL
  end

  def leaders_version
    memberships = Membership.joins(:participant)
    staff = memberships.where(associable: self)
                       .or(memberships.where(associable_type: "AuxiliarCompany", associable_id: auxiliar_company_id))
                       .order("memberships.id")
                       .pluck("memberships.id", "memberships.associable_type", "participants.id", "participants.updated_at")
    Digest::SHA256.hexdigest([ auxiliar_company_id, staff ].to_json)
  end

  def room_occupancy
    participants.where.not(room: [ nil, "" ]).group(:room).order(:room).count
  end

  def room_occupancy_by_gender
    participants.where.not(room: [ nil, "" ]).group(:room, :gender).order(:room).count
                .each_with_object({}) { |((room, gender), count), map| (map[room] ||= {})[gender] = count }
  end

  def staff_status
    case counselors.size
    when 2.. then :complete
    when 1 then :missing_counselor
    else :no_counselors
    end
  end

  def staff_complete?
    staff_status == :complete
  end

  def male_counselor
    counselors.find { |c| c.gender == "H" }
  end

  def female_counselor
    counselors.find { |c| c.gender == "M" }
  end

  def male_auxiliar
    auxiliars.find { |a| a.gender == "H" }
  end

  def female_auxiliar
    auxiliars.find { |a| a.gender == "M" }
  end

  private
    def name_from_number
      self.name = "Compañía #{number}" if number.present? && (new_record? || number_changed?)
    end
end
