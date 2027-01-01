class Participant < ApplicationRecord
  has_one :user, dependent: :destroy
  belongs_to :company, optional: true
  belongs_to :left_company, class_name: "Company", optional: true
  belongs_to :logistics_area, optional: true

  has_one :checkin, dependent: :destroy
  has_many :training_attendances, dependent: :destroy
  has_many :assignments, dependent: :destroy
  has_many :stake_followers, dependent: :destroy
  has_many :activity_notes, dependent: :delete_all
  has_many :infirmary_visits, dependent: :destroy
  has_many :memberships, dependent: :destroy
  has_many :companies, through: :memberships, source: :associable, source_type: "Company"
  has_many :auxiliar_companies, through: :memberships, source: :associable, source_type: "AuxiliarCompany"

  default_scope { where(practice: false, reserved_at: nil) }

  enum :rol, { director: 0, coordinador: 1, auxiliar: 2, consejero: 3, logistica: 5, joven: 6, director_logistica: 7,
               consejero_asistente: 8 }

  ROLE_LABELS = {
    "director" => "Director", "coordinador" => "Coordinador", "auxiliar" => "Coordinador auxiliar", "consejero" => "Consejero",
    "consejero_asistente" => "Consejero asistente", "logistica" => "Logística", "director_logistica" => "Director de logística",
    "joven" => "Joven"
  }.freeze
  enum :stake, { bello_horizonte: 0, las_americas: 1, villa_flor: 2, puerto_cabezas: 3 }
  enum :ward, {
    bello_horizonte: 0, ciudad_jardin: 1, ducuali: 2, la_maximo_jerez: 3, la_rotonda: 4, primavera: 5, waspan: 6,
    catorce_de_septiembre: 7, los_laureles: 8, rene_polanco: 9, villa_flor: 10, villa_venezuela: 11,
    bocana: 12, ciudadela: 13, las_americas: 14, las_mercedes: 15, loma_verde: 16, ruben_dario: 17, san_benito: 18, tipitapa: 19,
    bilwi: 20, el_caminante: 21, lamlaya: 22, loma_verde_puerto_cabezas: 23, puerto_cabezas: 24
  }, prefix: true

  STAKE_LABELS = {
    "bello_horizonte" => "Estaca Bello Horizonte", "villa_flor" => "Estaca Villa Flor",
    "las_americas" => "Estaca Las Américas", "puerto_cabezas" => "Distrito Puerto Cabezas"
  }.freeze

  WARD_LABELS = {
    "bello_horizonte" => "Barrio Bello Horizonte", "ciudad_jardin" => "Barrio Ciudad Jardín", "ducuali" => "Barrio Ducuali",
    "la_maximo_jerez" => "Barrio La Máximo Jerez", "la_rotonda" => "Barrio La Rotonda", "primavera" => "Rama Primavera",
    "waspan" => "Rama Waspán",
    "catorce_de_septiembre" => "Barrio La Catorce de Septiembre", "los_laureles" => "Barrio Los Laureles",
    "rene_polanco" => "Barrio René Polanco", "villa_flor" => "Barrio Villa Flor", "villa_venezuela" => "Barrio Villa Venezuela",
    "bocana" => "Rama Bocana", "ciudadela" => "Barrio Ciudadela", "las_americas" => "Barrio Las Américas",
    "las_mercedes" => "Barrio Las Mercedes", "loma_verde" => "Barrio Loma Verde", "ruben_dario" => "Barrio Rubén Darío",
    "san_benito" => "Rama San Benito", "tipitapa" => "Rama Tipitapa",
    "bilwi" => "Rama Bilwi", "el_caminante" => "Rama El Caminante", "lamlaya" => "Rama Lamlaya",
    "loma_verde_puerto_cabezas" => "Rama Loma Verde", "puerto_cabezas" => "Rama Puerto Cabezas"
  }.freeze

  WARDS_BY_STAKE = {
    "bello_horizonte" => %w[bello_horizonte ciudad_jardin ducuali la_maximo_jerez la_rotonda primavera waspan],
    "villa_flor" => %w[catorce_de_septiembre los_laureles rene_polanco villa_flor villa_venezuela],
    "las_americas" => %w[bocana ciudadela las_americas las_mercedes loma_verde ruben_dario san_benito tipitapa],
    "puerto_cabezas" => %w[bilwi el_caminante lamlaya loma_verde_puerto_cabezas puerto_cabezas]
  }.freeze

  def self.ward_label(ward)
    WARD_LABELS.fetch(ward.to_s, ward.to_s.titleize)
  end

  def self.stake_short_name(stake)
    STAKE_LABELS[stake.to_s]&.sub(/\A(Estaca|Distrito) /, "") || stake.to_s.titleize
  end

  def self.stake_options
    stakes.keys.map { |key| [ stake_short_name(key), key ] }
  end

  OTHER_STAKE = "otra".freeze
  enum :shirt_number, { xs: 0, s: 1, m: 2, l: 3, xl: 4 }
  enum :gender, { M: 0, H: 1 }
  enum :event_attendance, { confirmada: 0, no_asistira: 1 }, prefix: true
  EVENT_ATTENDANCE_LABELS = { "confirmada" => "Asistencia confirmada", "no_asistira" => "No asistirá" }.freeze

  GENDER_LABELS = { "H" => "Hombre", "M" => "Mujer" }.freeze

  store_accessor :contact_info, :phone_number, :email_address, :emergency_contact_number, :emergency_contact_name, :emergency_contact_relation,
                 :emergency_contact_email, :emergency_contact_2_number, :emergency_contact_2_name, :emergency_contact_2_relation,
                 :emergency_contact_2_email, :bishop_name, :bishop_email
  store_accessor :person_in_charge, :m_person_in_charge, :h_person_in_charge
  store_accessor :medical_info, :medical_information, :emotional_information, :diet, :additional_medical_notes

  validates :first_name, :last_name, :shirt_number, :gender, presence: true
  validates :age, numericality: { greater_than: 0, less_than: 80, allow_nil: true }
  validate :birth_date_or_age
  validate :stake_and_ward

  before_validation -> { self[:age] = age_on(Date.current) }, if: -> { birth_date.present? }
  before_validation :tidy_stake_and_ward
  before_validation :normalize_place_names

  after_save :sync_membership_gender

  before_save :set_place_aside, if: :not_coming?
  before_save -> { self.logistics_area_id = nil }, if: -> { will_save_change_to_rol? && !logistica? && !director_logistica? }

  validate :counselor_slot_free, if: -> { consejero? && company_id.present? &&
                                          (will_save_change_to_company_id? || will_save_change_to_rol? || will_save_change_to_gender?) }
  validate :branch_slot_free, if: -> { branch_staff? && persisted? && will_save_change_to_gender? }
  validate :chosen_branch_free, if: -> { branch_staff? && @auxiliar_company_id.present? }
  after_save :place_in_branch, if: -> { branch_staff? && defined?(@auxiliar_company_id) }
  before_save -> { self.company_id = nil }, if: -> { will_save_change_to_rol? && rol_was == "consejero" && !joven? }
  after_save :sync_counselor_membership, if: -> { saved_change_to_company_id? || saved_change_to_rol? }
  after_save -> { memberships.where(role: :auxiliar).destroy_all }, if: -> { saved_change_to_rol? && !auxiliar? }
  after_save -> { memberships.where(role: :consejero_asistente).destroy_all }, if: -> { saved_change_to_rol? && !consejero_asistente? }

  normalizes :identity_document, with: ->(value) { value.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence }
  before_create :assign_code, unless: :practice?

  # Un tercer director o coordinador sería un problema de seguridad: son roles con acceso total.
  LEADERSHIP_ROLES = %w[director coordinador director_logistica].freeze
  validate :one_per_gender_in_leadership, if: -> { new_record? || will_save_change_to_rol? || will_save_change_to_gender? }

  CODE_PREFIX = "P".freeze
  CODE_FORMAT = /\A#{CODE_PREFIX}-\d{4,}\z/
  CODE_LOCK_KEY = 4_217_001
  CODE_SETTING = "participant_code_last".freeze

  def self.normalize_code(input)
    match = input.to_s.strip.match(/\A#{CODE_PREFIX}?[\s-]*(\d{1,6})\z/i)
    match && format("#{CODE_PREFIX}-%04d", match[1].to_i)
  end

  PRACTICE_JOVENES = [ [ "Sofía", "M" ], [ "Valeria", "M" ], [ "Mateo", "H" ], [ "Daniel", "H" ] ].freeze

  def self.practice_jovenes
    PRACTICE_JOVENES.map do |first_name, gender|
      unscoped.find_or_create_by!(practice: true, first_name: first_name) do |participant|
        participant.assign_attributes(last_name: "Práctica", gender: gender, rol: :joven, age: 15, shirt_number: :m,
                                      stake: "bello_horizonte", ward: "bello_horizonte", room: "Práctica",
                                      medical_information: "Alergia al maní (de práctica)",
                                      emergency_contact_name: "Contacto de práctica", emergency_contact_number: "0000 0000")
      end
    end
  end

  def self.practice_jovenes_for(company)
    practice_jovenes.each do |participant|
      participant.company = company
      participant.readonly!
    end
  end

  def practice_company
    case rol
    when "consejero" then counselor_scope.first
    when "auxiliar", "consejero_asistente" then auxiliar_scope[:companies].first
    end
  end

  attr_writer :auxiliar_company_id
  attr_accessor :held_bed

  def auxiliar_company_id
    return @auxiliar_company_id if defined?(@auxiliar_company_id)

    memberships.find { |membership| membership.associable_type == "AuxiliarCompany" && membership.role == rol }&.associable_id
  end

  def branch_staff?
    auxiliar? || consejero_asistente?
  end

  def self.in_reserve
    unscoped.where(practice: false).where.not(reserved_at: nil)
  end

  def reservable?
    persisted? && !practice? && !reserved? && !user&.superadmin?
  end

  def reserved?
    reserved_at.present?
  end

  def reserve!
    transaction do
      memberships.destroy_all
      stake_followers.destroy_all
      release_place! if joven?
      update_columns(reserved_at: Time.current, company_id: nil, room: nil, updated_at: Time.current)
      if user
        user.sessions.destroy_all
        user.update_columns(access_grants: [])
      end
    end
  end

  def restore_from_reserve!
    transaction do
      update_columns(reserved_at: nil, updated_at: Time.current)
      restore_place! if joven? && !not_coming?
    end
  end

  def not_coming?
    joven? && event_attendance_no_asistira?
  end

  def arrived?
    checkin.present?
  end

  def left_place
    [ left_company&.name, ("cuarto #{left_room}" if left_room.present?) ].compact.to_sentence(two_words_connector: " y ")
  end

  def leadership_occupant
    return unless LEADERSHIP_ROLES.include?(rol.to_s) && gender.present?

    Participant.where(rol: rol, gender: gender).where.not(id: id).first
  end

  # Sin validaciones: una ficha importada con otro dato pendiente también debe poder confirmarse.
  def answer_event_attendance!(answer, by:)
    @place_note = nil
    with_lock do
      next false if event_attendance == answer || (answer.to_s == "no_asistira" && arrived?)

      update_columns(event_attendance: answer, event_attendance_at: (Time.current if answer), event_attendance_by: (by if answer),
                     updated_at: Time.current)
      not_coming? ? release_place! : restore_place!
      true
    end
  end

  def event_attendance_summary
    text = case event_attendance
    when "confirmada" then "Confirmó que #{full_name} asistirá al FSY"
    when "no_asistira" then "Marcó que #{full_name} no asistirá al FSY"
    else "Quitó la confirmación de asistencia de #{full_name}"
    end
    @place_note ? "#{text} (#{@place_note})" : text
  end

  def missing_permits
    SignedPermits::KINDS.reject { |_, info| public_send(info[:ficha]).attached? }.keys
  end

  def formatted_identity_document
    doc = identity_document.to_s
    doc.match?(/\A\d{13}[A-Z]\z/) ? "#{doc[0, 3]}-#{doc[3, 6]}-#{doc[9, 5]}" : doc.presence
  end

  def self.find_by_badge(value)
    value = value.to_s.strip.split("/").last.to_s.split("?").first.to_s
    find_by(id: value) || ((code = normalize_code(value)) && find_by(code: code))
  end

  scope :jovenes, -> { where(rol: "joven") }
  scope :staff,   -> { where(rol: [ "logistica", "director_logistica", "coordinador", "director", "consejero", "auxiliar", "consejero_asistente" ]) }
  scope :not_coming, -> { joven.event_attendance_no_asistira }
  scope :coming, -> { where("participants.rol IS DISTINCT FROM ? OR participants.event_attendance IS DISTINCT FROM ?", rols[:joven], event_attendances[:no_asistira]) }
  scope :search_by_name, ->(query) { where("first_name ILIKE :q OR last_name ILIKE :q", q: "%#{query}%") if query.present? }
  scope :search_full_name, ->(query) {
    term = "%#{sanitize_sql_like(I18n.transliterate(query.to_s.strip).downcase)}%"
    where("translate(lower(concat_ws(' ', first_name, last_name)), :accented, :plain) LIKE :term",
          accented: AuditLog::ACCENTS[0], plain: AuditLog::ACCENTS[1], term: term)
  }
  scope :by_stake, ->(stake) { where(stake: stake) if stake.present? }
  scope :by_ward, ->(ward) { where(ward: ward) if ward.present? }
  scope :by_gender, ->(gender) { where(gender: gender) if gender.present? }
  scope :by_company, ->(query) {
    term = query.to_s.strip
    next if term.blank?

    if term.match?(/\A\d+\z/)
      joins(:company).where(companies: { number: term.to_i })
    else
      joins(:company).where("companies.name ILIKE :q OR companies.nickname ILIKE :q", q: "%#{sanitize_sql_like(term)}%")
    end
  }
  scope :by_role, ->(role) { where(rol: role) if role.present? }

  CRITICAL_MEDICAL = {
    "Alergia" => /alerg|anafila|epipen|epinefrina/,
    "Asma" => /asma|inhalador|salbutamol/,
    "Diabetes" => /diabet|insulina|glucosa|glucemia/,
    "Epilepsia" => /epilep|convulsi/,
    "Corazón" => /cardi|corazon|marcapaso|arritmia/,
    "Sangrado" => /hemofil|anticoagul/
  }.freeze
  MEDICAL_NONE = [ "ninguna", "ninguno", "ninguna.", "sin restricciones", "sin restriccion", "sin alergias",
                   "sin dieta", "n/a", "na", "no", "-", "--" ].freeze

  CARE_FILTERS = { "medical_information" => "Con información médica", "diet" => "Con dieta especial" }.freeze
  EMOTIONAL_FILTER = { "emotional_information" => "Con información emocional" }.freeze

  def self.care_filters(emotional: false)
    emotional ? CARE_FILTERS.merge(EMOTIONAL_FILTER) : CARE_FILTERS
  end

  scope :by_care, ->(field, emotional: false) { with_medical_note(field) if care_filters(emotional: emotional).key?(field.to_s) }

  DOCUMENT_PENDING_FILTERS = {
    "sin_documentos" => "Sin documentos o permisos completos", "sin_identificacion" => "Sin identificación",
    "sin_formulario" => "Sin formulario de inscripción firmado", "sin_autorizacion" => "Sin autorización firmada"
  }.freeze
  JOVEN_PENDING_FILTERS = {
    "sin_compania" => "Sin compañía", "sin_cuarto" => "Sin cuarto", "sin_emergencia" => "Sin contacto de emergencia",
    "sin_nacimiento" => "Sin fecha de nacimiento", "sin_talla" => "Sin talla de camisa",
    "sin_asistencia" => "Sin asistencia confirmada", "no_asistira" => "No asistirán", **DOCUMENT_PENDING_FILTERS
  }.freeze
  STAFF_PENDING_FILTERS = { "sin_cuenta" => "Sin cuenta", "sin_entrar" => "Con cuenta, sin entrar" }.freeze

  scope :by_pending, ->(key) {
    case key.to_s
    when "sin_compania" then coming.where(company_id: nil)
    when "sin_cuarto" then coming.where("btrim(coalesce(participants.room, '')) = ''")
    when "sin_emergencia"
      where("btrim(coalesce(participants.contact_info ->> 'emergency_contact_number', '')) = ''")
        .where("btrim(coalesce(participants.contact_info ->> 'emergency_contact_2_number', '')) = ''")
    when "sin_nacimiento" then where(birth_date: nil)
    when "sin_talla" then where(shirt_number: nil)
    when "sin_documentos" then by_pending("sin_identificacion").or(by_pending("sin_formulario")).or(by_pending("sin_autorizacion"))
    when "sin_identificacion"
      where("btrim(coalesce(participants.identity_document, '')) = ''").where.not(id: DocumentTracking.attached("identity_document_photo"))
    when "sin_formulario" then where.not(id: DocumentTracking.attached("signed_registration_form"))
    when "sin_autorizacion" then where.not(id: DocumentTracking.attached("signed_authorization"))
    when "sin_asistencia" then where(event_attendance: nil)
    when "no_asistira" then not_coming
    when "sin_cuenta" then where.missing(:user)
    when "sin_entrar" then joins(:user).where(users: { first_signed_in_at: nil })
    end
  }

  ADDED_FILTERS = { "hoy" => "Hoy", "7" => "Últimos 7 días", "30" => "Últimos 30 días", "fecha" => "Desde una fecha…" }.freeze

  def self.added_since_date(key, from = nil)
    case key.to_s
    when "hoy" then Date.current
    when "7", "30" then Date.current - key.to_i
    when "fecha" then Date.strptime(from.to_s, "%d/%m/%Y")
    end
  rescue Date::Error
    nil
  end

  scope :added_since, ->(date) { where(created_at: date.beginning_of_day..).reorder(created_at: :desc, id: :desc) }

  scope :with_medical_note, ->(field) {
    where("btrim(coalesce(medical_info ->> :field, '')) <> ''", field: field.to_s)
      .where("lower(btrim(medical_info ->> :field)) <> ALL (ARRAY[:none]::text[])", field: field.to_s, none: MEDICAL_NONE)
  }

  has_one_attached :identity_document_photo
  has_one_attached :signed_registration_form
  has_one_attached :signed_authorization
  has_one_attached :avatar do |attachable|
   attachable.variant :small, resize_to_fill: [ 128, 128 ], format: :webp, saver: { quality: 75, strip: true },
   preprocessed: true
   attachable.variant :thumb, resize_to_limit: [ 300, 300 ],
   preprocessed: true
   attachable.variant :preview, resize_to_limit: [ 1200, 1200 ],
   preprocessed: true
  end

  AVATAR_PRELOAD = { avatar_attachment: { blob: { variant_records: { image_attachment: :blob } } } }.freeze

  def full_name
    "#{first_name} #{last_name}"
  end

  def initials
    "#{first_name.to_s.strip.first}#{last_name.to_s.strip.first}".upcase
  end

  def nickname
    preferred = ImportRowEvaluator.normalize(preferred_name)
    preferred_name.strip if preferred.present? && [ first_name, full_name ].none? { ImportRowEvaluator.normalize(_1) == preferred }
  end

  def stake=(value)
    @other_stake_chosen = value.to_s == OTHER_STAKE
    super(@other_stake_chosen ? nil : value)
  end

  def stake_choice
    stake || (OTHER_STAKE if other_stake.present? || @other_stake_chosen)
  end

  def stake_name
    (self.class.stake_short_name(stake) if stake) || other_stake.presence
  end

  def ward_name
    ward ? self.class.ward_label(ward) : other_ward.presence
  end

  def inscription_date
    date_of_inscription || created_at&.to_date
  end

  def age
    birth_date ? age_on(Date.current) : super
  end

  def age_on(date)
    return if birth_date.nil?

    date.year - birth_date.year - ((date.month > birth_date.month || (date.month == birth_date.month && date.day >= birth_date.day)) ? 0 : 1)
  end

  VIEW_AS_ROLES = %w[director coordinador director_logistica logistica auxiliar consejero consejero_asistente joven].freeze

  def self.view_as_sample(rol)
    where(rol: rol).includes(:user, :logistics_area, :auxiliar_companies).order(:id).min_by do |participant|
      in_place = case rol.to_s
      when "consejero" then participant.counselor_scope.any?
      when "auxiliar", "consejero_asistente" then participant.auxiliar_companies.any?
      when "logistica" then participant.logistics_area.present?
      when "joven"     then participant.company_id.present?
      else true
      end
      [ participant.user ? 0 : 1, in_place ? 0 : 1 ]
    end
  end

  def arrived?
    checkin.present?
  end

  def self.critical_medical_labels(*values)
    notes = values.select { |value| value.to_s.strip.present? && !MEDICAL_NONE.include?(value.to_s.strip.downcase) }
    text = I18n.transliterate(notes.join(" ").downcase)
    CRITICAL_MEDICAL.select { |_, pattern| text.match?(pattern) }.keys
  end

  def critical_medical_labels
    self.class.critical_medical_labels(medical_information, diet)
  end

  def care_needs
    needs = []
    needs << :emocional unless CareNote.nothing_to_attend?(emotional_information)
    needs << :salud if critical_medical_labels.any? || !CareNote.nothing_to_attend?(medical_information)
    needs << :dieta unless CareNote.nothing_to_attend?(diet)
    needs
  end

  def staff_member?
    !joven?
  end

  def self.role_label(rol)
    ROLE_LABELS.fetch(rol.to_s, rol.to_s.humanize)
  end

  def role_label
    self.class.role_label(rol)
  end

  def self.data_by_age
    group(Arel.sql(sanitize_sql_array([ "COALESCE(date_part('year', age(?::date, birth_date))::int, participants.age)", Date.current ]))).count
  end

  def self.jovenes_count
    jovenes.count
  end

  def self.staff_count
    staff.count
  end

  def self.stake_count
    group(:stake).count.transform_keys { |stake| stake ? stake_short_name(stake) : "Otras estacas" }
  end

  def self.role_count
    where.not(rol: nil).group(:rol).count
  end

  def self.male_count
    where(gender: "H").count
  end

  def self.female_count
    where(gender: "M").count
  end

  def self.shirt_count
    group(:shirt_number).count
  end

  scope :coordinators, -> { where(rol: :coordinador) }
  scope :auxiliars,    -> { where(rol: :auxiliar) }
  scope :counselors,   -> { where(rol: :consejero) }

  def auxiliar_scope
    @auxiliar_scope ||= begin
      company = auxiliar_companies.first
      companies = company ? company.companies.includes(:counselors).to_a : []
      { auxiliar_company: company, counselors: companies.flat_map(&:counselors).uniq, companies: companies }
    end
  end

  def care_company_ids
    @care_company_ids ||= case rol
    when "consejero" then counselor_scope.map(&:id)
    when "auxiliar", "consejero_asistente" then auxiliar_scope[:companies].map(&:id)
    end
  end

  def reload(*)
    @care_company_ids = nil
    @auxiliar_scope = nil
    @counselor_scope = nil
    super
  end

  def counselor_scope
    @counselor_scope ||= companies.includes(:auxiliar_company).load
  end

  private
    def set_place_aside
      self.left_company_id = company_id if company_id
      self.left_room = room if room.present?
      self.company_id = self.room = nil
    end

    def release_place!
      left = { left_company_id: company_id || left_company_id, left_room: room.presence || left_room }
      update_columns(left.merge(company_id: nil, room: nil))
      reset_places
      @place_note = "dejó: #{left_place}" if left_place.present?
    end

    def restore_place!
      return if left_company_id.nil? && left_room.blank?

      wanted = left_room.presence
      back = room.presence || (wanted if wanted && left_bed_free?)
      update_columns(company_id: company_id || left_company_id, room: back, left_company_id: nil, left_room: nil)
      reset_places
      returned = [ company&.name, ("cuarto #{room}" if room.present?) ].compact
      @place_note = [ ("volvió a: #{returned.to_sentence(two_words_connector: " y ")}" if returned.any?),
                      ("ya no hay cama en el cuarto #{wanted}" if wanted && back.nil?) ].compact.join("; ").presence
    end

    def reset_places
      association(:company).reset
      association(:left_company).reset
    end

    def left_bed_free?
      # Dos que vuelven a la vez no deben ocupar la misma cama.
      hotel_room = Room.lock.find_by(number: left_room)
      sleeping = Participant.where(room: left_room).where.not(id: id).pluck(:gender, :rol)
      return hotel_room.purpose_auto? && hotel_room.bed_for?(self, sleeping) if hotel_room

      sleeping.all? { |other_gender, other_rol| other_gender == gender && other_rol == "joven" }
    end

    def birth_date_or_age
      if birth_date.nil? && age.blank?
        errors.add(:birth_date, "no puede estar en blanco")
      elsif birth_date && birth_date > Date.current
        errors.add(:birth_date, "no puede ser en el futuro")
      end
    end

    def normalize_place_names
      self.other_stake = PlaceName.stake(other_stake) if other_stake_changed?
      self.other_ward = PlaceName.ward(other_ward) if other_ward_changed?
      self.bishop_name = PlaceName.bishop_name(bishop_name) if bishop_name_changed?
      self.bishop_email = PlaceName.email(bishop_email) if bishop_email_changed?
    end

    def tidy_stake_and_ward
      if stake.present?
        self.other_stake = self.other_ward = nil
      else
        self.ward = nil
      end
    end

    def stake_and_ward
      if stake.blank?
        if joven? && other_stake.present?
          errors.add(:stake, "tiene que ser una de las que participan: «#{other_stake}» solo se acepta para el staff")
        elsif other_stake.blank?
          errors.add(:stake, "no puede estar en blanco")
        end
      elsif ward.present? && (will_save_change_to_stake? || will_save_change_to_ward?) && !WARDS_BY_STAKE.fetch(stake, []).include?(ward)
        errors.add(:base, "#{self.class.ward_label(ward)} no es de la #{STAKE_LABELS[stake]}")
      end
    end

    def sync_membership_gender
      if saved_change_to_gender?
        memberships.update_all(gender: gender)
      end
    end

    def counselor_slot_free
      taken = Membership.includes(:participant)
                        .where(associable_type: "Company", associable_id: company_id, role: :consejero, gender: Participant.genders[gender])
                        .where.not(participant_id: id).first
      return unless taken

      errors.add(:base, "#{taken.associable.name} ya tiene #{gender == 'M' ? 'consejera' : 'consejero'}: #{taken.participant.full_name}. " \
                        "Quítalo primero desde la compañía.")
    end

    def chosen_branch_free
      branch = AuxiliarCompany.find_by(id: @auxiliar_company_id)
      return errors.add(:base, "Esa compañía auxiliar ya no existe.") unless branch

      taken = Membership.where(associable: branch, role: rol, gender: Participant.genders[gender]).where.not(participant_id: id).includes(:participant).first
      errors.add(:base, "#{branch.name} ya tiene #{role_label.downcase} #{gender == 'M' ? 'mujer' : 'hombre'}: #{taken.participant.full_name}.") if taken
    end

    def place_in_branch
      current = memberships.where(associable_type: "AuxiliarCompany", role: rol)
      return if current.pluck(:associable_id) == [ @auxiliar_company_id.presence ].compact

      current.destroy_all
      memberships.create!(associable: AuxiliarCompany.find(@auxiliar_company_id)) if @auxiliar_company_id.present?
    end

    def branch_slot_free
      taken = Membership.where(role: rol, gender: Participant.genders[gender]).where.not(participant_id: id)
                        .where(associable_type: "AuxiliarCompany", associable_id: memberships.where(role: rol).select(:associable_id))
                        .includes(:participant).first
      return unless taken

      errors.add(:base, "#{taken.associable.name} ya tiene #{role_label.downcase} #{gender == 'M' ? 'mujer' : 'hombre'}: #{taken.participant.full_name}. " \
                        "Quítalo primero desde la compañía auxiliar.")
    end

    def sync_counselor_membership
      in_companies = memberships.where(associable_type: "Company", role: :consejero)
      if consejero? && company_id.present?
        in_companies.where.not(associable_id: company_id).destroy_all
        memberships.find_or_create_by!(associable_type: "Company", associable_id: company_id)
      else
        in_companies.destroy_all
      end
    end

    def one_per_gender_in_leadership
      occupant = leadership_occupant
      return unless occupant

      errors.add(:base, "Ya hay #{Participant.role_label(rol).downcase} #{gender == 'M' ? 'mujer' : 'hombre'}: #{occupant.full_name} (solo uno por género)")
    end

    # Candado de Postgres: dos registradores a la vez no sacan el mismo código. El último entregado queda en AppSetting para que borrar la ficha más nueva no libere su número (su gafete impreso sigue en circulación).
    def assign_code
      return if code.present?

      self.class.connection.execute("SELECT pg_advisory_xact_lock(#{CODE_LOCK_KEY})")
      used = Participant.unscoped.where.not(code: nil).maximum(Arel.sql("substring(code from 3)::int")) || 0
      number = [ used, AppSetting[CODE_SETTING].to_i ].max + 1
      AppSetting[CODE_SETTING] = number.to_s
      self.code = format("#{CODE_PREFIX}-%04d", number)
    end
end
