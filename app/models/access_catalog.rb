module AccessCatalog
  Item = Data.define(:key, :group, :name, :detail, :icon, :check, :partial, :partial_note, :menu, :lendable) do
    def initialize(partial: nil, partial_note: nil, menu: [], lendable: true, **rest) = super
    def held_by?(user) = check.to_proc.call(user) ? true : false
    def partly_held_by?(user) = partial&.to_proc&.call(user) ? true : false
  end

  GROUPS = {
    "general" => [ "Todo a la vez", "shield-check", :primary ],
    "participantes" => [ "Participantes", "users", :green ],
    "evento" => [ "Evento", "calendar-days", :indigo ],
    "logistica" => [ "Logística", "boxes", :teal ],
    "seguimiento" => [ "Seguimiento", "clipboard-check", :rose ]
  }.freeze

  ITEMS = [
    Item.new(key: "total", group: "general", name: "Acceso total", icon: "shield-check", check: :full_access?,
             detail: "Ve y edita fichas, compañías, cuartos, inventario, enfermería y reserva. La agenda, las alertas, las cuentas y los gastos se dan aparte."),
    Item.new(key: "abierto", group: "participantes", name: "Ver compañías y jóvenes antes de abrirlos", icon: "lock-keyhole-open", check: :early_viewer?,
             detail: "No le afecta que dirección los tenga cerrados en el Plan de apertura."),
    Item.new(key: "registro", group: "participantes", name: "Registro", icon: "scan-line", check: :checkin_committee?,
             partial: :checkin_registrar?, partial_note: "Escanea llegadas", menu: %w[Registro Documentos Autorregistro],
             detail: "Escanea llegadas y registra y edita jóvenes. Incluye los documentos de los obispos y el autorregistro."),
    Item.new(key: "documentos", group: "participantes", name: "Documentos de los obispos", icon: "file-user", check: :bishop_forms_manager?,
             partial: :document_tracking_viewer?, partial_note: "Solo sus estacas", menu: %w[Documentos],
             detail: "Crea los enlaces de los obispos, revisa lo que mandan y ve el avance de todas las estacas."),
    Item.new(key: "autorregistro", group: "participantes", name: "Autorregistro", icon: "clipboard-pen", check: :self_registrations_reviewer?,
             partial: :registration_links_manager?, partial_note: "Solo enlaces de logística", menu: %w[Autorregistro],
             detail: "Crea los enlaces de jóvenes y revisa y aprueba a quien se registra por su cuenta."),
    Item.new(key: "cargar", group: "participantes", name: "Cargar jóvenes desde Excel", icon: "file-up", check: :participant_importer?, menu: %w[Reportes],
             detail: "Sube el Excel de jóvenes. Las compañías y el staff solo los carga el acceso total."),
    Item.new(key: "agenda", group: "evento", name: "Editar la agenda", icon: "calendar-days", check: :agenda_manager?,
             detail: "Crea, cambia y borra actividades y capacitaciones, y las enlaza al manual."),
    Item.new(key: "alertas", group: "evento", name: "Enviar alertas", icon: "megaphone", check: :alert_manager?, menu: %w[Alertas],
             detail: "Escribe avisos para todo el evento, por rol o a personas."),
    Item.new(key: "registros", group: "evento", name: "Abrir y cerrar registros", icon: "toggle-right", check: :scan_manager?,
             detail: "En Configuración enciende la llegada y las capacitaciones, y maneja la pantalla para TV."),
    Item.new(key: "contenido", group: "evento", name: "Subir manuales y videos", icon: "book-open", check: :content_manager?,
             detail: "Sube, cambia y quita los manuales y los videos."),
    Item.new(key: "inventario", group: "logistica", name: "Usar el inventario", icon: "boxes", check: :inventory_member?, menu: %w[Inventario],
             detail: "Ve los artículos y anota entradas y salidas."),
    Item.new(key: "inventarios", group: "logistica", name: "Crear inventarios", icon: "package-plus", check: :inventory_manager?, menu: %w[Inventario],
             detail: "Además de usarlos, crea, cambia y borra inventarios."),
    Item.new(key: "comidas", group: "logistica", name: "Comidas", icon: "utensils", check: :meals_manager?, menu: %w[Comidas],
             detail: "Decide cuántos platos se esperan, escanea las comidas y las cierra con el hotel."),
    Item.new(key: "finanzas", group: "logistica", name: "Ver finanzas", icon: "wallet", check: :finance_viewer?, menu: %w[Finanzas],
             detail: "Ve el presupuesto y los gastos, sin mover nada."),
    Item.new(key: "gastos", group: "logistica", name: "Presentar gastos", icon: "receipt", check: :finance_operator?, menu: %w[Finanzas],
             detail: "Presenta gastos y los consolida con su factura. Aprobarlos nunca se presta."),
    Item.new(key: "cuartos", group: "logistica", name: "Ordenar cuartos", icon: "bed-double", check: :rooms_manager?, menu: %w[Cuartos],
             detail: "Configura el hotel, ordena los cuartos y cambia a las personas de cuarto."),
    Item.new(key: "areas", group: "logistica", name: "Áreas de logística", icon: "layout-grid", check: :logistics_areas_manager?, menu: %w[Áreas],
             detail: "Arma los comités y decide qué puede hacer cada área."),
    Item.new(key: "conteo", group: "seguimiento", name: "Conteo general", icon: "moon-star", check: :general_night_attendance_viewer?,
             partial: ->(user) { user.night_attendance_viewer? || user.participant&.consejero? }, partial_note: "Solo sus compañías", menu: %w[Conteo],
             detail: "Ve el conteo de todas las compañías. Solo mira: no le da listas que pasar."),
    Item.new(key: "asignaciones", group: "seguimiento", name: "Delegar asignaciones", icon: "clipboard-check", check: :general_assignment_delegator?,
             partial: :assignment_delegator?, partial_note: "Solo a los suyos", menu: %w[Asignaciones],
             detail: "Asigna tareas a cualquiera, menos a dirección, coordinación y directores de logística."),
    Item.new(key: "reportes", group: "seguimiento", name: "Reportes", icon: "file-text", check: :participant_reports_viewer?,
             partial: :reports_viewer?, partial_note: "Solo inventario", menu: %w[Reportes],
             detail: "Descarga todos los reportes del evento, gafetes incluidos."),
    Item.new(key: "historial", group: "seguimiento", name: "Historial", icon: "clipboard-clock", check: :audit_log_viewer?, menu: %w[Historial],
             detail: "Ve quién hizo cada cambio en la app."),
    Item.new(key: "preparacion", group: "seguimiento", name: "Preparación del evento", icon: "list-checks", check: :event_readiness_viewer?,
             detail: "Ve en su inicio lo que falta antes del evento y a quiénes les falta."),
    Item.new(key: "cuentas", group: "seguimiento", name: "Cuentas del staff y jóvenes", icon: "key-round", check: :account_manager?, menu: [ "Acceso del hotel" ],
             detail: "Crea cuentas y restablece contraseñas, menos las de dirección, coordinación y de quien tenga accesos a dedo."),
    Item.new(key: "enfermeria", group: "seguimiento", name: "Atender en enfermería", icon: "heart-pulse", check: :infirmary_operator?, lendable: false,
             detail: "Ingresa, da de alta y lee las notas clínicas. Viene del área de Enfermería o del acceso total."),
    Item.new(key: "reserva", group: "participantes", name: "Reserva", icon: "archive", check: :reserve_manager?, lendable: false,
             detail: "Guarda, devuelve o borra fichas. Viene con el acceso total."),
    Item.new(key: "apertura", group: "evento", name: "Abrir compañías y jóvenes", icon: "door-open", check: :company_reveal_manager?, lendable: false,
             detail: "Los abre para todo el staff. Es de dirección y coordinación."),
    Item.new(key: "aprobar", group: "logistica", name: "Aprobar gastos", icon: "badge-check", check: :expense_approver?, lendable: false,
             detail: "Es del matrimonio director y del director de logística.")
  ].freeze

  LENDABLE = ITEMS.select(&:lendable).freeze
  KEYS = LENDABLE.map(&:key).freeze
  BY_KEY = ITEMS.index_by(&:key).freeze

  def self.fetch(key) = BY_KEY.fetch(key.to_s)

  def self.names(keys) = KEYS.intersection(keys).map { |key| fetch(key).name }

  def self.menu_for(user)
    KEYS.select { |key| user.granted?(key) }.flat_map { |key| fetch(key).menu }.uniq
  end

  def self.states_for(user)
    probe = user.dup
    probe.access_grants = []
    by_role, partly = LENDABLE.partition { |item| item.held_by?(probe) }.map(&:to_set)
    partly.select! { |item| item.partly_held_by?(probe) }
    sources = KEYS.select { |key| user.granted?(key) }.each_with_object({}) do |key, found|
      probe.access_grants = [ key ]
      LENDABLE.each { |item| found[item] ||= fetch(key).name if item.key != key && item.held_by?(probe) }
    end

    LENDABLE.index_with do |item|
      if by_role.include?(item) then [ :role ]
      elsif user.granted?(item.key) then [ :granted ]
      elsif sources.key?(item) then [ :included, sources[item] ]
      elsif partly.include?(item) then [ :partial, item.partial_note ]
      else [ :none ]
      end
    end
  end

  def self.role_state(item, rol)
    user = User.new(participant: Participant.new(rol: rol))
    return :yes if item.held_by?(user)
    return :area if rol.to_s == "logistica" && areas_giving(item).any?

    item.partly_held_by?(user) ? :part : :no
  end

  def self.areas_giving(item)
    LogisticsArea::FLAGS.keys.select do |flag|
      item.held_by?(User.new(participant: Participant.new(rol: :logistica, logistics_area: LogisticsArea.new(flag => true))))
    end
  end
end
