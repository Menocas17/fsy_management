class Activity < ApplicationRecord
  CATEGORY_LABELS = {
    "devocional" => "Devocional", "comida" => "Comida", "clase" => "Clase o taller",
    "actividad" => "Actividad", "especial" => "Especial", "traslado" => "Traslados"
  }.freeze

  CATEGORY_STYLES = {
    "devocional" => { block: "bg-primary-500/15 border-primary-500 text-primary-700 dark:text-primary-300", dot: "bg-primary-500", pill: "bg-primary-500/15 text-primary-700 dark:text-primary-300" },
    "comida" => { block: "bg-cat-amber/20 border-cat-amber text-cat-amber-ink", dot: "bg-cat-amber", pill: "bg-cat-amber/20 text-cat-amber-ink" },
    "clase" => { block: "bg-cat-indigo/15 border-cat-indigo text-cat-indigo-ink", dot: "bg-cat-indigo", pill: "bg-cat-indigo/15 text-cat-indigo-ink" },
    "actividad" => { block: "bg-cat-green/15 border-cat-green text-cat-green-ink", dot: "bg-cat-green", pill: "bg-cat-green/15 text-cat-green-ink" },
    "especial" => { block: "bg-cat-rose/15 border-cat-rose text-cat-rose-ink", dot: "bg-cat-rose", pill: "bg-cat-rose/15 text-cat-rose-ink" },
    "traslado" => { block: "bg-ink-500/15 border-ink-500 text-ink-700", dot: "bg-ink-500", pill: "bg-ink-500/15 text-ink-700" }
  }.freeze

  ROLE_NOTES = {
    logistics_notes: { label: "Logística", roles: %w[logistica director_logistica], icon: "truck" },
    counselors_notes: { label: "Consejeros y coordinadores auxiliares", roles: %w[consejero auxiliar consejero_asistente], icon: "user-check" },
    youth_notes: { label: "Jóvenes", roles: %w[joven], icon: "users" },
    hotel_notes: { label: "Hotel", roles: Participant.rols.keys - %w[joven], icon: "concierge-bell" }
  }.freeze

  MANUAL_PAGE_COLUMNS = { "lideres" => "lideres_manual_page", "joven" => "joven_manual_page" }.freeze

  COMPANY_LEAD_LABELS = {
    "nadie" => "No se reparte", "consejeros" => "Uno de los consejeros, o los dos", "joven" => "Un joven de la compañía"
  }.freeze

  has_many :activity_responsibles, dependent: :destroy
  has_many :responsibles, through: :activity_responsibles, source: :participant
  has_many :alerts, dependent: :nullify
  has_many :activity_notes, dependent: :delete_all
  has_many :headcounts, dependent: :delete_all
  has_one :meal, dependent: :destroy
  has_many :leads, class_name: "ActivityLead", dependent: :delete_all
  has_many :tasks, class_name: "ActivityTask", inverse_of: :activity, dependent: :destroy

  enum :category, { devocional: 0, comida: 1, clase: 2, actividad: 3, especial: 5, traslado: 6 }, prefix: true
  enum :audience, { todos: 0, por_roles: 1 }, prefix: true

  enum :company_lead, { nadie: 0, consejeros: 1, joven: 2 }, prefix: true

  attr_accessor :date, :start_time, :end_time

  before_validation :compose_schedule
  before_validation :keep_staff_days_for_staff
  after_save :replace_tasks, if: -> { @task_lines }
  before_save -> { self.reminder_sent_at = nil }, if: :will_save_change_to_ends_at?

  validates :title, presence: true, length: { maximum: 120 }
  validates :starts_at, :ends_at, presence: true
  validate :ends_after_it_starts
  validate :within_the_event_days
  validate :roles_listed_for_role_activities
  validate :task_lines_fit

  STAFF_ROLES = (Participant.rols.keys - %w[joven]).freeze

  def self.event_days
    Rails.configuration.x.staff_start_on..Rails.configuration.x.agenda_end_on
  end

  def self.days_for(participant)
    first = participant&.joven? ? Rails.configuration.x.event_start_on : event_days.first
    first..event_days.last
  end

  def self.staff_day?(day)
    day < Rails.configuration.x.event_start_on
  end

  scope :visible_to, ->(participant) { participant&.joven? ? where(starts_at: Rails.configuration.x.event_start_on.beginning_of_day..) : all }

  scope :chronological, -> { order(:starts_at, :id) }
  scope :for_day, ->(day) { where(starts_at: day.all_day).chronological }
  scope :between, ->(first_day, last_day) { where(starts_at: first_day.beginning_of_day..last_day.end_of_day).chronological }

  def day
    starts_at.to_date
  end

  def duration_minutes
    ((ends_at - starts_at) / 60).round
  end

  def duration_label
    hours, minutes = duration_minutes.divmod(60)
    [ ("#{hours} h" if hours.positive?), ("#{minutes} min" if minutes.positive?) ].compact.join(" ").tr(" ", "\u00A0")
  end

  def time_range
    "#{SpanishDates.clock(starts_at)} – #{SpanishDates.clock(ends_at)}"
  end

  def name
    title
  end

  def category_label
    CATEGORY_LABELS.fetch(category, category)
  end

  def styles
    CATEGORY_STYLES.fetch(category, CATEGORY_STYLES["actividad"])
  end

  def audience_label
    return "Todos los participantes" if audience_todos?

    target_roles.map { |role| Participant.role_label(role) }.to_sentence(two_words_connector: " y ", last_word_connector: " y ")
  end

  def responsible_names
    responsibles.map(&:full_name).to_sentence(two_words_connector: " y ", last_word_connector: " y ")
  end

  def for_role?(role)
    audience_todos? || target_roles.include?(role.to_s)
  end

  def only_staff_eats?
    staff_only_meal? || self.class.staff_day?(day)
  end

  def diner_roles
    only_staff_eats? ? STAFF_ROLES : Participant.rols.keys
  end

  def task_lines
    (@task_lines || tasks.map(&:text)).join("\n")
  end

  def task_lines=(text)
    @task_lines = text.to_s.lines.map { |line| line.sub(/\A\s*[-•*]\s+/, "").squish }.compact_blank.uniq
  end

  def tasks_replaced?
    @tasks_replaced || false
  end

  def notes_for(participant, hotel: false)
    notes = hotel ? ROLE_NOTES.slice(:hotel_notes) : ROLE_NOTES
    notes.filter_map do |field, meta|
      text = public_send(field)
      next if text.blank?
      next unless participant.nil? || meta[:roles].include?(participant.rol.to_s) || manager_role?(participant)

      meta.merge(text: text)
    end
  end

  def manual_page(kind)
    self[MANUAL_PAGE_COLUMNS.fetch(kind.to_s)]
  end

  def manual_sections_for(user)
    MANUAL_PAGE_COLUMNS.keys.intersection(Manual.kinds_for(user)).filter_map do |kind|
      next unless (page = manual_page(kind))

      manual = Manual.for(kind)
      { manual: manual, page: page } if manual.available?
    end
  end

  def self.linked_to_manual?(kind)
    where.not(MANUAL_PAGE_COLUMNS.fetch(kind.to_s) => nil).exists?
  end

  def schedule_line
    "#{SpanishDates.long(starts_at.to_date)} · #{time_range}#{" · #{location}" if location.present?}"
  end

  private
    def task_lines_fit
      return unless @task_lines

      errors.add(:base, "La lista de preparación admite hasta #{ActivityTask::MAX_PER_ACTIVITY} cosas.") if @task_lines.size > ActivityTask::MAX_PER_ACTIVITY
      errors.add(:base, "Cada cosa por preparar admite hasta #{ActivityTask::MAX_LENGTH} letras.") if @task_lines.any? { |line| line.length > ActivityTask::MAX_LENGTH }
    end

    # Una línea que no cambió conserva su registro, y con él lo que ya marcó cada compañía.
    def replace_tasks
      lines, @task_lines = @task_lines, nil
      @tasks_replaced = tasks.reload.map(&:text) != lines
      return unless @tasks_replaced

      current = tasks.index_by(&:text)
      tasks.where.not(text: lines).destroy_all
      lines.each_with_index { |line, position| (current[line] || tasks.build(text: line)).update!(position: position) }
      tasks.reset
    end

    def manager_role?(participant)
      %w[director coordinador].include?(participant.rol.to_s)
    end

    def compose_schedule
      return if date.blank? || start_time.blank? || end_time.blank?

      self.starts_at = Time.zone.parse("#{date} #{start_time}")
      self.ends_at = Time.zone.parse("#{date} #{end_time}")
    end

    def keep_staff_days_for_staff
      return if starts_at.blank? || !self.class.staff_day?(starts_at.to_date)

      roles = audience_todos? ? [] : target_roles - %w[joven]
      self.audience = :por_roles
      self.target_roles = roles.presence || STAFF_ROLES
    end

    def ends_after_it_starts
      return if starts_at.blank? || ends_at.blank?

      errors.add(:ends_at, "debe ser posterior a la hora de inicio") if ends_at <= starts_at
    end

    def within_the_event_days
      return if starts_at.blank?
      return if self.class.event_days.cover?(starts_at.to_date)

      errors.add(:starts_at, "debe caer entre el #{SpanishDates.long(self.class.event_days.first, capitalize: false)} y el #{SpanishDates.long(self.class.event_days.last, capitalize: false)}")
    end

    def roles_listed_for_role_activities
      errors.add(:target_roles, "elige al menos un rol") if audience_por_roles? && target_roles.blank?
    end
end
