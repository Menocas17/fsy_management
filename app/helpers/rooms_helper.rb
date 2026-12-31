module RoomsHelper
  RoomTile = Struct.new(:room, :count, :gender, :kind, :companies, :roles, :spill, :issue, :holds, :counselor_companies, keyword_init: true) do
    def held? = room.purpose_matrimonio_area?
    def named = holds.to_a
    def taken = held? ? [ count, room.capacity ].max : count + named.size
    def free = room.purpose_fuera_de_uso? ? 0 : [ room.capacity - taken, 0 ].max
  end

  KIND_LABELS = {
    jovenes: "Jóvenes", consejeros: "Consejeros", coordinacion: "Coordinación y coord. auxiliares",
    direccion: "Matrimonio director", logistica: "Matrimonio de logística", comite_logistica: "Comité de logística",
    staff: "Staff", mixto: "Jóvenes y adultos"
  }.freeze
  KIND_ICONS = { consejeros: "shield-user", coordinacion: "users-round", direccion: "heart-handshake",
                 logistica: "heart-handshake", comite_logistica: "boxes", staff: "user-check", mixto: "triangle-alert" }.freeze
  TILE_TONES = {
    "M" => "bg-cat-indigo/15 text-cat-indigo-ink border-cat-indigo/30",
    "H" => "bg-cat-blue/15 text-cat-blue-ink border-cat-blue/30",
    mixed: "bg-cat-teal/15 text-cat-teal-ink border-cat-teal/30"
  }.freeze
  GENDER_TONES = { "M" => :indigo, "H" => :blue }.freeze

  def room_tiles_from_occupants(rooms, occupants_by_room, holds: BedHold.by_room(rooms))
    rooms.to_h do |room|
      people = occupants_by_room.fetch(room.number, [])
      held = holds.fetch(room.id, [])
      [ room.id, RoomTile.new(room: room, count: people.size, gender: single_gender(people + held.select(&:gender)), kind: room_kind(people),
                              companies: company_numbers(people), roles: people.map(&:rol).uniq,
                              issue: room_issue(room, people, held.size), holds: held) ]
    end
  end

  def room_tiles_from_plan(plan, rooms)
    rooms.to_h do |room|
      slot = plan.slot_for(room)
      tile = if slot
        people = slot.occupants.reject(&:held_bed)
        RoomTile.new(room: room, count: slot.occupants.size, gender: slot.gender || single_gender(slot.occupants),
                     kind: slot.kind, companies: company_numbers(slot.occupants), roles: people.map(&:rol).uniq, spill: slot.spill,
                     counselor_companies: company_numbers(people, :consejero?))
      else
        RoomTile.new(room: room, count: 0, companies: [], roles: [])
      end
      [ room.id, tile ]
    end
  end

  HEADCOUNT_GROUPS = {
    "Jóvenes · mujeres" => ->(person) { person.joven? && person.gender == "M" },
    "Jóvenes · hombres" => ->(person) { person.joven? && person.gender == "H" },
    "Consejeros" => ->(person) { person.consejero? },
    "Coordinación y auxiliares" => ->(person) { RoomPlanner::COORDINATION_ROLES.include?(person.rol) },
    "Logística" => ->(person) { person.logistica? },
    "Matrimonios" => ->(person) { RoomPlanner::COUPLES.value?(person.rol) },
    "Otros" => ->(_) { true }
  }.freeze

  def plan_headcount(plan)
    without_bed = plan.unplaced.to_set { |person, _| person.id }
    plan.people.group_by { |person| HEADCOUNT_GROUPS.find { |_, belongs| belongs.(person) }.first }
        .sort_by { |label, _| HEADCOUNT_GROUPS.keys.index(label) }
        .map { |label, people| [ label, people.size, people.count { |person| without_bed.exclude?(person.id) } ] }
  end

  def plan_beds(plan, rooms)
    usable = rooms.reject { |room| room.purpose_fuera_de_uso? || room.purpose_matrimonio_area? }
    free = Hash.new(0)
    usable.each do |room|
      slot = plan.slot_for(room)
      where = if slot.nil? then "en cuartos vacíos"
      else { "M" => "en cuartos de mujeres", "H" => "en cuartos de hombres" }.fetch(slot.gender, "en cuartos de matrimonios")
      end
      free[where] += [ slot ? slot.free : room.capacity, 0 ].max
    end
    { total: usable.sum(&:capacity), free: free.select { |_, beds| beds.positive? }, held: rooms.select(&:purpose_matrimonio_area?).sum(&:capacity),
      named: plan.slots.values.sum { |slot| slot.occupants.count(&:held_bed) } }
  end

  def logistics_rooms(plan)
    plan.slots.values.filter_map do |slot|
      count = slot.occupants.count(&:logistica?)
      [ slot.room.number, count, count < slot.occupants.size ] if count.positive?
    end.sort_by(&:first)
  end

  def room_tile_title(tile)
    parts = [ "Cuarto #{tile.room.number}", "#{tile.taken} de #{tile.room.capacity} camas" ]
    parts << (tile.gender ? Hallway::GENDER_LABELS[tile.gender] : "Hombres y mujeres") if tile.count.positive?
    parts << KIND_LABELS[tile.kind] if tile.kind && tile.kind != :jovenes
    parts << "Con cama apartada: #{hold_names(tile.named)}" if tile.named.any?
    parts << "Compañía #{tile.companies.join(" y ")}" if tile.companies.present?
    parts << tile.room.purpose_label unless tile.room.purpose_auto?
    parts << "En un pasillo del otro género" if tile.spill
    parts << tile.issue if tile.issue
    parts.join(" · ")
  end

  # Cómo se pinta un cuarto en el mapa del hotel (data-state; los colores, en .hotel-map de application.css):
  # rosa las jóvenes, azul los jóvenes, índigo los cuartos de adultos (consejeros, coordinación, los
  # matrimonios, logística), «mixed» jóvenes de los dos géneros (se marca para revisar), libre, fuera de uso
  # y «unused» si el plano lo tiene pero el hotel configurado no.
  def map_room_state(tile)
    return "unused" unless tile
    return "staff" if tile.count.zero? && (tile.held? || (tile.named.any? && !tile.room.purpose_fuera_de_uso?))
    return (tile.room.purpose_fuera_de_uso? ? "off" : "empty") if tile.count.zero?
    return "staff" unless %i[jovenes mixto].include?(tile.kind)

    tile.gender || "mixed"
  end

  MAP_STATE_LABELS = {
    "M" => "Mujeres", "H" => "Hombres", "staff" => "Staff", "empty" => "Libre", "off" => "Fuera de uso",
    "unused" => "No se usa", "mixed" => "Mixto", "pending" => "Por confirmar"
  }.freeze

  ROOM_SYMBOLS = {
    "shield-user" => "Consejeros", "users-round" => "Coordinación", "heart-handshake" => "Matrimonio",
    "boxes" => "Logística", "user-check" => "Staff combinado", "triangle-alert" => "Revisar", "ban" => "Fuera de uso"
  }.freeze

  def room_symbol(tile)
    return unless tile
    return "triangle-alert" if tile.issue || tile.spill
    return "ban" if tile.room.purpose_fuera_de_uso? && tile.count.zero?
    return "heart-handshake" if tile.held?

    KIND_ICONS[tile.kind]
  end

  MapFilter = Data.define(:key, :label)

  def map_company_filters(tiles)
    tiles.flat_map(&:companies).uniq.sort.map do |number|
      MapFilter.new(key: "compania-#{number}", label: "Compañía #{number}")
    end
  end

  def map_role_filters(tiles)
    present = tiles.flat_map(&:roles).uniq
    Participant::ROLE_LABELS.filter_map do |rol, label|
      MapFilter.new(key: "rol-#{rol}", label: label) if present.include?(rol)
    end
  end

  def map_filter_keys(tile)
    return if tile.nil? || tile.count.zero?

    (tile.companies.union(tile.counselor_companies.to_a).map { |number| "compania-#{number}" } + tile.roles.map { |rol| "rol-#{rol}" }).join(" ")
  end

  MAP_KEY_PLACES = %w[01 02 04 10 S4 S5].freeze

  # Ancho de la píldora de una referencia: su nombre medido en 12 px de Onest.
  def map_place_chip_width(name)
    (30 + name.length * 6.7).round
  end

  def free_bed_groups(tiles)
    groups = tiles.select { |tile| tile.free.positive? }.group_by do |tile|
      if tile.taken.zero? then "Cuartos vacíos"
      else { "M" => "En cuartos de mujeres", "H" => "En cuartos de hombres" }.fetch(tile.gender, "En otros cuartos")
      end
    end
    groups.slice("En cuartos de mujeres", "En cuartos de hombres", "En otros cuartos", "Cuartos vacíos")
  end

  def free_room_detail(tile)
    room = tile.room
    who = if tile.kind then KIND_LABELS[tile.kind]
    elsif tile.named.any? then "Con cama apartada"
    elsif !room.purpose_auto? then "Apartado: #{room.purpose_label}"
    elsif room.hallway.gender then Hallway::GENDER_LABELS[room.hallway.gender]
    end
    [ "Pasillo #{room.hallway.name}", who ].compact.join(" · ")
  end

  def bed_hold_candidates(staff)
    staff.map { |person| [ [ person.full_name, person.role_label, ("Hoy en el #{person.room}" if person.room.present?) ].compact.join(" · "), person.id ] }
  end

  def hold_names(holds)
    holds.group_by(&:label).map { |label, group| group.one? ? label : "#{label} (#{group.size})" }.join(", ")
  end

  def empty_room_text(room)
    if room.purpose_fuera_de_uso? then "Está fuera de uso: el ordenamiento no lo toma."
    elsif room.purpose_matrimonio_area? then "Es para un matrimonio del área que no está en la app: cuenta como lleno y no se toca."
    else "Nadie tiene este cuarto en su ficha."
    end
  end

  def can_open_ficha?(person)
    !(person.joven? && Current.user.jovenes_hidden?)
  end

  def room_ficha_link(person, volver: nil, **options, &block)
    return tag.div(class: options[:class], data: options[:data], &block) unless can_open_ficha?(person)

    link_to(participant_path(person, volver: volver), **options, &block)
  end

  def room_person_detail(person)
    [ person.role_label, company_label_for(person) ].compact.join(" · ")
  end

  def planned_room_change(person, number)
    return "Sigue en su cuarto" if person.room == number

    person.room.present? ? "Hoy en el #{person.room}" : "Hoy sin cuarto"
  end

  def room_change_link(person, text: "Cambiar", extra: nil)
    link_to room_change_path(person), class: button_classes(:secondary, size: :sm, extra: [ "relative shrink-0 whitespace-nowrap max-md:h-11", extra ].compact.join(" ")),
            aria: { label: "Cambiar de cuarto a #{person.full_name}" }, title: "Cambiar de cuarto",
            data: { turbo_frame: "room_change", turbo_prefetch: false, room_change_open: person.id } do
      icon("arrow-left-right", class: "size-4") + text
    end
  end

  def room_change_button(person, text, room:, icon_name:, partner: nil, query: nil)
    label = partner ? "Intercambiar a #{person.full_name} con #{partner.full_name}" : "Mover a #{person.full_name} al cuarto #{room.number}"
    button_to room_change_path(person), params: { cuarto: room.number, desde: person.room, con: partner&.id, q: query }.compact,
              form: { data: { turbo_frame: "room_change" } }, disabled: Current.viewing_as?, aria: { label: label },
              class: "inline-flex items-center gap-1 min-h-11 md:min-h-9 px-3 rounded-inner border border-primary-100 bg-primary-50 text-label font-bold text-primary-700 " \
                     "whitespace-nowrap hover:bg-primary-100 disabled:opacity-50 disabled:cursor-not-allowed dark:bg-primary-700/30 dark:hover:bg-primary-700/50 dark:border-primary-700 dark:text-primary-100 cursor-pointer transition" do
      icon(icon_name, class: "size-3.5") + text
    end
  end

  private
    def single_gender(people)
      genders = people.map(&:gender).uniq
      genders.first if genders.size == 1
    end

    def company_numbers(people, belongs = :joven?)
      people = people.select(&belongs)
      return [] if company_number_hidden?(people.first)

      people.filter_map { |person| person.company&.number }.uniq.sort
    end

    def room_kind(people)
      return if people.empty?

      roles = people.map(&:rol).uniq
      return :jovenes if roles == [ "joven" ]
      return :mixto if roles.include?("joven")
      return :consejeros if roles == [ "consejero" ]
      return :direccion if roles == [ "director" ]
      return :logistica if roles == [ "director_logistica" ]
      return :coordinacion if (roles - RoomPlanner::COORDINATION_ROLES).empty?
      return :comite_logistica if (roles - RoomPlanner::LOGISTICS_ROLES).empty?

      :staff
    end

    def room_issue(room, people, held)
      Room.issues_for(people, room, held: held).first
    end
end
