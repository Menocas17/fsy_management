module NavigationHelper
  def view_as_return_label
    Current.real_user&.superadmin? ? "Volver a superadmin" : "Volver a tu vista"
  end

  def nav_sections
    @nav_sections ||= build_nav_sections
  end

  def build_nav_sections
    sections = if Current.user&.hotel? then hotel_nav_sections
    elsif Current.user&.participant&.joven? then joven_nav_sections
    else staff_nav_sections
    end
    sections.filter_map do |section|
      items = section[:items].compact.map { |item| item.merge(is_nav: true, locked: nav_lock_for(item[:text])) }
      section.merge(items: items, active: items.any? { |item| nav_item_active?(**item) }) if items.any?
    end
  end

  NAV_LOCKS = {
    companies: { title: "Las compañías aún están cerradas",
                 text: "Todavía no puedes entrar aquí. Dirección abrirá las compañías y te llegará un aviso en cuanto te dé acceso." },
    jovenes: { title: "Los jóvenes aún están cerrados",
               text: "Todavía no puedes ver a los jóvenes. Dirección los abrirá y te llegará un aviso en cuanto te dé acceso." }
  }.freeze

  def nav_lock_for(text)
    user = Current.user
    return if user.nil? || user.hotel?

    key = case text
    when "Compañías" then :companies if user.company_hidden?
    when "Staff", "Escanear gafete" then :companies if user.counselor_company_hidden?
    when "Jóvenes", "Conteo" then :jovenes if user.jovenes_hidden?
    when "Cuartos" then :jovenes if user.room_occupants_hidden?
    when "Enfermería" then :jovenes if user.jovenes_hidden? && !user.infirmary_operator?
    end
    key && (user.company_hidden? ? NAV_LOCKS[:companies] : NAV_LOCKS.fetch(key))
  end

  def hotel_nav_sections
    [
      { id: nil, label: nil, items: [
        { text: "Agenda", url: agenda_path, lucide_icon: "calendar-days", active_paths: [ agenda_path ] },
        { text: "Mapa", url: hotel_map_path, lucide_icon: "map", active_paths: [ hotel_map_path ] },
        { text: "Jóvenes", url: hotel_guests_path, lucide_icon: "users", active_paths: [ hotel_guests_path ] },
        { text: "Resumen", url: hotel_summary_path, lucide_icon: "chart-column", active_paths: [ hotel_summary_path ] },
        { text: "Tutoriales", url: video_tutorials_path, lucide_icon: "graduation-cap", active_paths: [ video_tutorials_path ] }
      ] }
    ]
  end

  def joven_nav_sections
    [
      { id: nil, label: nil, items: [
        { text: "Inicio", url: dashboard_path, lucide_icon: "house" },
        ({ text: "Mi compañía", url: my_company_path, lucide_icon: "building-2" } if Current.user.participant.company_id),
        { text: "Agenda", url: agenda_path, lucide_icon: "calendar-days", active_paths: [ agenda_path ] },
        { text: "Manuales", url: manuals_path, lucide_icon: "book-open", active_paths: [ manuals_path ] },
        { text: "Videos", url: videos_path, lucide_icon: "clapperboard", active_paths: [ videos_path ] },
        { text: "Tutoriales", url: video_tutorials_path, lucide_icon: "graduation-cap", active_paths: [ video_tutorials_path ] }
      ] },
      { id: "cuenta", label: "Mi cuenta", items: [
        { text: "Mi perfil", url: myprofile_participants_path, lucide_icon: "id-card" },
        { text: "Configuración", url: settings_path, lucide_icon: "settings" }
      ] }
    ]
  end

  def staff_nav_sections
    [
      { id: nil, label: nil, items: [
        { text: "Inicio", url: dashboard_path, lucide_icon: "house" }
      ] },
      { id: "participantes", label: "Participantes", items: [
        { text: "Jóvenes", url: participants_path, lucide_icon: "users", section: "jovenes",
          active_paths: [ participants_path ], except_paths: [ staff_participants_path, myprofile_participants_path ] },
        { text: "Staff", url: staff_participants_path, lucide_icon: "user-check", section: "staff",
          active_paths: [ staff_participants_path ] },
        { text: "Compañías", url: companies_path, lucide_icon: "building-2", section: "companies", active_paths: [ companies_path, auxiliar_companies_path ] },
        { text: "Organigrama", url: organigrama_path, lucide_icon: "network" },
        ({ text: "Reserva", url: reserves_path, lucide_icon: "archive", active_paths: [ reserves_path ] } if Current.user&.reserve_manager?),
        ({ text: "Documentos", url: Current.user.bishop_forms_manager? ? document_submissions_path : document_trackings_path, lucide_icon: "file-user",
           active_paths: [ document_submissions_path ] } if Current.user&.document_tracking_viewer?),
        ({ text: "Autorregistro", url: Current.user.self_registrations_reviewer? ? self_registrations_path : registration_links_path,
           lucide_icon: "clipboard-pen", active_paths: [ self_registrations_path, registration_links_path ] } if Current.user&.registration_links_manager?)
      ] },
      { id: "evento", label: "Evento", items: [
        { text: "Agenda", url: agenda_path, lucide_icon: "calendar-days", active_paths: [ agenda_path, activities_path ] },
        { text: "Manuales", url: manuals_path, lucide_icon: "book-open", active_paths: [ manuals_path ] },
        { text: "Videos", url: videos_path, lucide_icon: "clapperboard", active_paths: [ videos_path ] },
        { text: "Tutoriales", url: video_tutorials_path, lucide_icon: "graduation-cap", active_paths: [ video_tutorials_path ] },
        ({ text: "Registro", url: checkins_path, lucide_icon: "scan-line", active_paths: [ checkins_path ] } if Current.user&.checkin_registrar?),
        ({ text: "Alertas", url: alerts_path, lucide_icon: "megaphone", active_paths: [ alerts_path ] } if Current.user&.alert_manager?)
      ] },
      { id: "logistica", label: "Logística", items: [
        ({ text: "Áreas", url: logistics_areas_path, lucide_icon: "layout-grid", active_paths: [ logistics_areas_path ] } if Current.user&.logistics_areas_manager?),
        ({ text: "Inventario", url: inventories_path, lucide_icon: "boxes",
           active_paths: [ inventories_path, "/articulos" ] } if Current.user&.inventory_member?),
        ({ text: "Comidas", url: meals_path, lucide_icon: "utensils", active_paths: [ meals_path ] } if Current.user&.meals_manager?),
        ({ text: "Finanzas", url: finances_path, lucide_icon: "wallet", active_paths: [ finances_path ] } if Current.user&.finance_viewer?),
        ({ text: "Cuartos", url: rooms_path, lucide_icon: "bed-double", active_paths: [ rooms_path ], except_paths: [ room_map_path ] } if Current.user&.rooms_viewer?),
        ({ text: "Mapa del hotel", url: room_map_path, lucide_icon: "map", active_paths: [ room_map_path ] } if Current.user&.rooms_viewer?),
        ({ text: "Acceso del hotel", url: hotel_accounts_path, lucide_icon: "concierge-bell", active_paths: [ hotel_accounts_path ] } if Current.user&.account_manager?)
      ] },
      { id: "seguimiento", label: "Seguimiento", items: [
        ({ text: "Reportes", url: reports_path, lucide_icon: "file-text",
           active_paths: [ reports_path, participant_imports_path ] } if Current.user&.reports_viewer?),
        night_attendance_nav_item,
        ({ text: "Asignaciones", url: assignments_path, lucide_icon: "clipboard-check",
           active_paths: [ assignments_path ] } if Current.user&.assignment_delegator?),
        ({ text: "Enfermería", url: infirmary_visits_path, lucide_icon: "heart-pulse",
           active_paths: [ infirmary_visits_path ] } if Current.user&.infirmary_viewer?),
        ({ text: "Historial", url: audit_logs_path, lucide_icon: "clipboard-clock" } if Current.user&.audit_log_viewer?)
      ] }
    ]
  end

  def simple_mode?
    Current.user&.simple_mode? || false
  end

  def simple_bar_items
    [
      { text: "Inicio", url: dashboard_path, icon: "house" },
      simple_own_item,
      { text: "Agenda", url: agenda_path, icon: "calendar-days", active_paths: [ agenda_path, activities_path ] }
    ].map { |item| item.merge(active: nav_item_active?(url: item[:url], active_paths: item.fetch(:active_paths, []))) }
  end

  def simple_own_item
    participant = Current.user.participant
    case participant&.rol
    when "joven"
      return { text: "Mi compañía", url: my_company_path, icon: "building-2" } if participant.company_id
      return { text: "Mi perfil", url: myprofile_participants_path, icon: "id-card" }
    when "consejero"
      company = participant.counselor_scope.first
      return { text: "Mi compañía", url: company_path(company), icon: "building-2" } if company
    when "auxiliar", "consejero_asistente"
      auxiliar_company = participant.auxiliar_scope[:auxiliar_company]
      return { text: "Compañías", url: auxiliar_company_path(auxiliar_company), icon: "building-2", locked: nav_lock_for("Compañías") } if auxiliar_company
    when "director_logistica"
      return { text: "Logística", url: logistics_areas_path, icon: "layout-grid", active_paths: [ logistics_areas_path ] }
    when "logistica"
      return simple_area_item(participant.logistics_area, skip_checkin: true)
    end
    return { text: "Mi perfil", url: myprofile_participants_path, icon: "id-card" } if Current.user.company_hidden?

    { text: "Compañías", url: companies_path, icon: "building-2", active_paths: [ companies_path, auxiliar_companies_path ] }
  end

  def simple_area_item(area, skip_checkin: false)
    if area&.menu_button then area_menu_button(area.menu_button)
    elsif area&.checkin? && !skip_checkin then { text: "Registro", url: checkins_path, icon: "scan-line", active_paths: [ checkins_path ] }
    elsif area&.nursing? then { text: "Enfermería", url: infirmary_visits_path, icon: "heart-pulse", active_paths: [ infirmary_visits_path ] }
    elsif area&.finance? then { text: "Finanzas", url: finances_path, icon: "wallet", active_paths: [ finances_path ] }
    elsif skip_checkin && area&.checkin? then { text: "Documentos", url: document_submissions_path, icon: "file-user", active_paths: [ document_submissions_path ] }
    else area_menu_button("inventario")
    end
  end

  def area_menu_button(key)
    case key
    when "inventario" then { text: "Inventario", url: inventories_path, icon: "boxes", active_paths: [ inventories_path, "/articulos" ] }
    when "companias" then { text: "Compañías", url: companies_path, icon: "building-2", active_paths: [ companies_path, auxiliar_companies_path ], locked: nav_lock_for("Compañías") }
    when "jovenes" then { text: "Jóvenes", url: participants_path, icon: "users", locked: nav_lock_for("Jóvenes") }
    when "comidas" then { text: "Comidas", url: meals_path, icon: "utensils", active_paths: [ meals_path ] }
    when "dietas" then { text: "Dietas", url: participants_path(care: "diet"), icon: "utensils", locked: nav_lock_for("Jóvenes") }
    when "videos" then { text: "Videos", url: videos_path, icon: "clapperboard", active_paths: [ videos_path ] }
    when "mapa" then { text: "Mapa", url: room_map_path, icon: "map", active_paths: [ room_map_path ] }
    end
  end

  def simple_center
    if Current.user.global_searcher? then :search
    elsif Current.user.checkin_member? then :checkin
    elsif Current.user.participant then :qr
    end
  end

  FULL_ACCESS_MORE_ITEMS = [ "Enfermería", "Conteo", "Asignaciones", "Historial", "Jóvenes", "Staff", "Organigrama", "Documentos",
                             "Alertas", "Manuales", "Videos", "Tutoriales", "Cuartos", "Comidas", "Acceso del hotel" ].freeze
  COUNSELOR_MORE_ITEMS = [ "Conteo", "Enfermería", "Asignaciones", "Organigrama", "Compañías", "Jóvenes", "Staff", "Documentos",
                          "Manuales", "Videos", "Tutoriales", "Cuartos" ].freeze

  def simple_more_items
    return joven_more_items if Current.user.participant&.joven?

    in_bar = simple_bar_items.pluck(:url)
    in_bar << checkins_path if simple_center == :checkin
    section_of = nav_sections.flat_map { |section| section[:items].map { |item| [ item[:text], section[:id] ] } }.to_h
    items = nav_items.reject { |item| in_bar.include?(item[:url]) }
                     .map { |item| { text: item[:text], url: item[:url], icon: item[:lucide_icon], locked: item[:locked], group: section_of[item[:text]] } }
    only = if Current.user.full_access? then FULL_ACCESS_MORE_ITEMS
    elsif Current.user.participant&.consejero? then COUNSELOR_MORE_ITEMS
    end
    only = (only | AccessCatalog.menu_for(Current.user)) if only
    items = only.filter_map { |text| items.find { |item| item[:text] == text } } if only
    items.reject! { |item| item[:text] == "Mapa del hotel" }
    if in_bar.exclude?(room_map_path) && (rooms = items.index { |item| item[:text] == "Cuartos" })
      items.insert(rooms + 1, items[rooms].merge(text: "Mapa del hotel", url: room_map_path, icon: "map", locked: nil))
    end
    [ { text: "Escanear gafete", url: scan_path, icon: "scan-qr-code", locked: nav_lock_for("Escanear gafete"), group: "atajos" }, *items ]
  end

  MORE_GROUPS = {
    "atajos" => [ "Atajos", :sun ],
    "seguimiento" => [ "Seguimiento", :rose ],
    "participantes" => [ "Participantes", :green ],
    "evento" => [ "Evento", :indigo ],
    "logistica" => [ "Logística", :teal ]
  }.freeze

  def simple_more_groups
    items = simple_more_items
    return [ { key: "joven", label: nil, tone: :sun, items: items } ] if Current.user.participant&.joven?

    MORE_GROUPS.filter_map do |key, (label, tone)|
      group_items = items.select { |item| item[:group] == key }
      { key: key, label: label, tone: tone, items: group_items } if group_items.any? || key == "atajos"
    end
  end

  def joven_more_items
    [
      ({ text: "Mi perfil", url: myprofile_participants_path, icon: "id-card" } if Current.user.participant.company_id),
      { text: "Manuales", url: manuals_path, icon: "book-open" },
      { text: "Videos", url: videos_path, icon: "clapperboard" },
      { text: "Tutoriales", url: video_tutorials_path, icon: "graduation-cap" },
      { text: "Configuración", url: settings_path, icon: "settings" }
    ].compact
  end

  def joven_sign_out_confirm
    { turbo_confirm: "¿Cerrar sesión?",
      turbo_confirm_detail: "Para volver a entrar necesitarás tu correo y tu contraseña.",
      turbo_confirm_button: "Sí, cerrar sesión" }
  end

  def night_attendance_nav_item
    if Current.user&.night_attendance_viewer?
      { text: "Conteo", url: night_attendances_path, lucide_icon: "moon-star", active_paths: [ night_attendances_path ] }
    elsif Current.user&.participant&.consejero? && (company = Current.user.participant.counselor_scope.first)
      { text: "Conteo", url: company_night_attendance_path(company), lucide_icon: "moon-star" }
    end
  end

  def nav_group_open?(section)
    section[:active] || !cookies[:fsy_nav_closed].to_s.split(".").include?(section[:id])
  end

  def nav_item_active?(url: nil, section: nil, active_paths: [], except_paths: [], disabled: false, **)
    return false if disabled || url.nil?
    return section.present? && params[:from] == section if params[:from].present?
    return section.present? && participant_nav_section == section if participant_nav_section
    return true if current_page?(url)
    return false if except_paths.any? { |path| request.path.start_with?(path) }

    active_paths.any? { |path| request.path.start_with?(path) }
  end

  def nav_items
    nav_sections.flat_map { |section| section[:items] }
  end

  def back_to(label, url)
    @page_back = { label: label, url: url }
    content_for :back do
      link_to url, title: "Volver a #{label}", data: { scroll_restore: true }, class: "shrink-0 inline-flex items-center gap-1.5 h-9 pl-2 pr-2.5 sm:pr-3 rounded-control border border-line bg-surface text-ink-700 hover:bg-muted transition" do
        safe_join([
          icon("arrow-left", class: "w-4 h-4 shrink-0"),
          tag.span(label, class: "max-w-[180px] truncate text-label font-semibold")
        ])
      end
    end
  end

  def back_to_origin(label, fallback)
    url = safe_return_to(fallback)
    back_to(url == fallback ? label : (page_label_for(url) || label), url)
  end

  def page_label_for(url)
    path = URI.parse(url).path.chomp("/")
    record_label = record_page_label(path)
    return record_label if record_label

    named = nav_items.filter_map { |item| [ URI.parse(item[:url]).path, item[:text] ] if item[:url] }
    extra = [ [ overview_companies_path, "Vista general" ], [ auxiliar_companies_path, "Compañías auxiliares" ],
              [ agenda_trainings_path, "Capacitaciones" ],
              [ room_plan_path, "Ordenar cuartos" ], [ hallways_path, "Configurar hotel" ] ]
    (extra + named).sort_by { |route, _| -route.length }.find { |route, _| path == route || path.start_with?("#{route}/") }&.last
  rescue URI::InvalidURIError
    nil
  end

  RECORD_PAGES = {
    "participants" => ->(id) { Participant.find_by(id: id)&.first_name },
    "companies" => ->(param) { Company.from_param(param).name },
    "auxiliar_companies" => ->(param) { AuxiliarCompany.from_param(param).name },
    "logistics_areas" => ->(id) { LogisticsArea.find_by(id: id)&.name },
    "trainings" => ->(id) { Training.find_by(id: id)&.name },
    "inventories" => ->(id) { Inventory.find_by(id: id)&.name },
    "inventory_items" => ->(id) { InventoryItem.find_by(code: id)&.name },
    "expenses" => ->(id) { Expense.find_by(id: id)&.concept },
    "rooms" => ->(number) { "Cuarto #{number}" if Room.exists?(number: number) }
  }.freeze

  def record_page_label(path)
    route = Rails.application.routes.recognize_path(path)
    return "Conteo" if route[:controller] == "night_attendances"
    return unless route[:action] == "show" && route[:id]

    RECORD_PAGES[route[:controller]]&.call(route[:id])
  rescue ActionController::RoutingError, ActiveRecord::RecordNotFound
    nil
  end

  def participants_back
    if params[:from] == "escaner"
      back_to "Escáner", safe_return_to(checkins_path)
    elsif params[:from] == "staff" || (params[:from].blank? && participant_nav_section == "staff")
      back_to_origin "Staff", staff_participants_path
    else
      back_to_origin "Jóvenes", participants_path
    end
  end

  def participant_nav_section
    return @participant_nav_section if defined?(@participant_nav_section)

    id = request.path[%r{\A/participants/(\h{8}-\h{4}-\h{4}-\h{4}-\h{12})(/|\z)}, 1]
    rol = id && Participant.where(id: id).pick(:rol)
    @participant_nav_section = rol && (rol == "joven" ? "jovenes" : "staff")
  end

  def page_back
    @page_back
  end

  def page_eyebrow
    content_for(:eyebrow).presence || Rails.configuration.x.event_name
  end

  def page_heading
    content_for(:heading).presence || content_for(:title).presence || "FSY Management"
  end

  def page_heading_tag
    content_for?(:page_h1) ? :p : :h1
  end
end
