module EventReadinessHelper
  READINESS_ROWS = {
    "sin_compania" => { icon: "building-2", label: "Sin compañía", done_label: "Todos los jóvenes tienen compañía",
                        hint: "Jóvenes a los que todavía no se les asigna compañía." },
    "sin_cuarto" => { icon: "bed-double", label: "Sin cuarto", done_label: "Todos los jóvenes tienen cuarto",
                      hint: "Jóvenes sin número de cuarto en su ficha." },
    "no_asistira" => { icon: "user-x", label: "No asistirán", done_label: "Nadie pendiente de pasar a la reserva",
                       hint: "Ya no cuentan en compañías ni cuartos. Pásalos a la reserva desde su ficha, o corrige la respuesta." },
    "sin_emergencia" => { icon: "phone-call", label: "Sin contacto de emergencia", done_label: "Todas las fichas tienen contacto de emergencia",
                          hint: "Fichas sin ningún teléfono a quién llamar si pasa algo." },
    "sin_nacimiento" => { icon: "cake", label: "Sin fecha de nacimiento", done_label: "Todas las fichas tienen fecha de nacimiento",
                          hint: "Sin ella, la edad y los cumpleaños de la semana no salen bien." },
    "sin_talla" => { icon: "shirt", label: "Sin talla de camisa", done_label: "Todas las fichas tienen talla de camisa",
                     hint: "Hace falta para encargar las camisas." },
    "sin_documentos" => { icon: "file-check", label: "Sin documentos completos", done_label: "Todos los jóvenes tienen sus documentos y permisos",
                          hint: "Les falta la identificación, el formulario de inscripción o la autorización firmada." },
    "sin_asistencia" => { icon: "user-check", label: "Sin asistencia confirmada", done_label: "Ya se sabe quiénes vienen",
                          hint: "Su obispo todavía no responde si vienen." },
    "sin_cuenta" => { icon: "key-round", label: "Sin cuenta", done_label: "Todo el staff tiene cuenta",
                      hint: "Staff que todavía no puede entrar a la app." },
    "sin_entrar" => { icon: "log-in", label: "Con cuenta, sin entrar", done_label: "Todo el staff con cuenta ya entró",
                      hint: "Recibieron la invitación, pero nunca han entrado." },
    "consejero_H" => { icon: "user", label: "Sin consejero (hombre)", done_label: "Todas las compañías tienen consejero",
                       hint: "Compañías sin consejero hombre asignado." },
    "consejero_M" => { icon: "user-round", label: "Sin consejera (mujer)", done_label: "Todas las compañías tienen consejera",
                       hint: "Compañías sin consejera mujer asignada." }
  }.freeze

  def readiness_groups(readiness, with_companies: false)
    jovenes_open = !Current.user.jovenes_hidden?
    missing = readiness[:companies]
    companies = with_companies && !Current.user.company_hidden? && missing.values.flatten.any? ?
                Company.where(id: missing.values.flatten.uniq).index_by(&:id) : {}

    joven_row = ->(key, count) do
      readiness_row(key, count, url: (participants_path(pendiente: key) if jovenes_open),
                                action: readiness_action(key))
    end

    [
      { id: "jovenes", title: "Jóvenes", icon: "users", tone: :green,
        rows: readiness[:jovenes].map { |key, count| joven_row.(key, count) } },
      { id: "fichas", title: "Fichas de los jóvenes", short: "Fichas", icon: "id-card", tone: :blue,
        rows: readiness[:fichas].map { |key, count| joven_row.(key, count) } },
      { id: "cuentas", title: "Cuentas del staff", short: "Cuentas", icon: "user-check", tone: :indigo,
        rows: readiness[:staff].map { |key, count| readiness_row(key, count, url: staff_participants_path(pendiente: key)) } },
      { id: "consejeros", title: "Consejeros por compañía", short: "Consejeros", icon: "building-2", tone: :amber,
        rows: %w[H M].map do |gender|
          readiness_row("consejero_#{gender}", missing[gender].size, companies: missing[gender].filter_map { |id| companies[id] })
        end }
    ].each { |group| group[:pending] = group[:rows].count { |row| !row[:done] } }
  end

  def readiness_totals(groups)
    rows = groups.flat_map { |group| group[:rows] }
    { total: rows.size, pending: rows.count { |row| !row[:done] } }
  end

  private
    def readiness_row(key, count, url: nil, action: nil, companies: [])
      READINESS_ROWS.fetch(key).merge(key: key, count: count, done: count.zero?,
                                      url: (url if count.positive?), action: (action if count.positive?), companies: companies)
    end

    def readiness_action(key)
      case key
      when "sin_compania" then { label: "Repartir jóvenes", url: company_plan_path(modo: "pendientes"), icon: "shuffle" } if full_company_access?
      when "sin_cuarto" then { label: "Ordenar cuartos", url: room_plan_path, icon: "bed-double" } if can_manage_rooms?
      when "sin_documentos", "sin_asistencia" then { label: "Avance por estaca", url: document_trackings_path, icon: "list-checks" } if Current.user.document_tracking_viewer?
      end
    end
end
