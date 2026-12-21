module RoomsHelper
  # Lo que muestra cada cuarto en la cuadrícula de pasillos: cuántos duermen ahí, de qué género (el color), para
  # quién es (el ícono), qué compañías y, en el tablero, lo que hay que revisar a mano.
  RoomTile = Struct.new(:room, :count, :gender, :kind, :companies, :spill, :issue, keyword_init: true)

  KIND_LABELS = {
    jovenes: "Jóvenes", consejeros: "Consejeros", coordinacion: "Coordinación y coord. auxiliares",
    direccion: "Matrimonio director", logistica: "Matrimonio de logística", comite_logistica: "Comité de logística",
    staff: "Staff", mixto: "Jóvenes y adultos"
  }.freeze
  KIND_ICONS = { consejeros: "shield-user", coordinacion: "users-round", direccion: "heart-handshake",
                 logistica: "heart-handshake", comite_logistica: "boxes", staff: "user-check", mixto: "triangle-alert" }.freeze
  # Mujeres en índigo y hombres en azul; un cuarto de los dos (un matrimonio), en teal. No en rosa: en este tablero
  # el rosa es lo que hay que revisar, y un pasillo de mujeres entero se leía como un error.
  TILE_TONES = {
    "M" => "bg-cat-indigo/15 text-cat-indigo-ink border-cat-indigo/30",
    "H" => "bg-cat-blue/15 text-cat-blue-ink border-cat-blue/30",
    mixed: "bg-cat-teal/15 text-cat-teal-ink border-cat-teal/30",
    empty: "bg-surface text-ink-700 border-line",
    off: "bg-canvas text-ink-300 border-dashed border-line"
  }.freeze
  GENDER_TONES = { "M" => :indigo, "H" => :blue }.freeze

  # De lo guardado en las fichas: quién duerme hoy en cada cuarto.
  def room_tiles_from_occupants(rooms, occupants_by_room)
    rooms.to_h do |room|
      people = occupants_by_room.fetch(room.number, [])
      [ room.id, RoomTile.new(room: room, count: people.size, gender: single_gender(people), kind: room_kind(people),
                              companies: company_numbers(people), issue: room_issue(room, people)) ]
    end
  end

  # De la propuesta del ordenamiento (RoomPlanner::Plan), sin guardar.
  def room_tiles_from_plan(plan, rooms)
    rooms.to_h do |room|
      slot = plan.slot_for(room)
      tile = if slot
        RoomTile.new(room: room, count: slot.occupants.size, gender: slot.gender || single_gender(slot.occupants),
                     kind: slot.kind, companies: company_numbers(slot.occupants), spill: slot.spill)
      else
        RoomTile.new(room: room, count: 0)
      end
      [ room.id, tile ]
    end
  end

  def room_tile_classes(tile)
    tone = if tile.count.zero? then tile.room.purpose_fuera_de_uso? ? :off : :empty
    else tile.gender || :mixed
    end
    ring = " ring-2 ring-cat-amber-solid" if tile.issue || tile.spill
    "#{TILE_TONES.fetch(tone)}#{ring}"
  end

  def room_tile_icon(tile)
    return "triangle-alert" if tile.issue || tile.spill
    return "ban" if tile.room.purpose_fuera_de_uso? && tile.count.zero?

    KIND_ICONS[tile.kind]
  end

  # Lo que dice el cuarto al pasarle el ratón y a los lectores de pantalla.
  def room_tile_title(tile)
    parts = [ "Cuarto #{tile.room.number}", "#{tile.count} de #{tile.room.capacity} camas" ]
    parts << (tile.gender ? Hallway::GENDER_LABELS[tile.gender] : "Hombres y mujeres") if tile.count.positive?
    parts << KIND_LABELS[tile.kind] if tile.kind && tile.kind != :jovenes
    parts << "Compañía #{tile.companies.join(" y ")}" if tile.companies.present?
    parts << tile.room.purpose_label unless tile.room.purpose_auto?
    parts << "En un pasillo del otro género" if tile.spill
    parts << tile.issue if tile.issue
    parts.join(" · ")
  end

  # De quién es el pasillo según quién duerme en él: Mujeres, Hombres o, si hay de los dos, Mixto.
  def hallway_gender(hallway, tiles)
    genders = hallway.rooms.filter_map { |room| tiles[room.id] }
                     .select { |tile| tile.count.positive? && %i[jovenes consejeros].include?(tile.kind) }
                     .map(&:gender).uniq
    return hallway.gender if genders.empty?

    genders.size == 1 ? genders.first : :mixed
  end

  # Cómo se pinta un cuarto en el mapa del hotel (data-state; los colores, en .hotel-map de application.css):
  # rosa las jóvenes, azul los jóvenes, índigo los cuartos de adultos (consejeros, coordinación, los
  # matrimonios, logística), «mixed» jóvenes de los dos géneros (se marca para revisar), libre, fuera de uso
  # y «unused» si el plano lo tiene pero el hotel configurado no.
  def map_room_state(tile)
    return "unused" unless tile
    return (tile.room.purpose_fuera_de_uso? ? "off" : "empty") if tile.count.zero?
    return "staff" unless %i[jovenes mixto].include?(tile.kind)

    tile.gender || "mixed"
  end

  MAP_STATE_LABELS = {
    "M" => "Mujeres", "H" => "Hombres", "staff" => "Staff", "empty" => "Libre", "off" => "Fuera de uso",
    "unused" => "No se usa", "mixed" => "Mixto", "pending" => "Por confirmar"
  }.freeze

  # Las referencias que se leen desde lejos; las demás aparecen al acercar.
  MAP_KEY_PLACES = %w[01 02 04 10 S4 S5].freeze

  # Ancho de la píldora de una referencia (su nombre en 12 px de Onest), para dibujarla en el SVG.
  def map_place_chip_width(name)
    (30 + name.length * 6.7).round
  end

  # El tono de una compañía en «Por compañía»: el ángulo áureo reparte 25 compañías sin que dos seguidas se
  # parezcan.
  def map_company_hue(number)
    ((number.to_i * 137.508) % 360).round
  end

  def hallway_gender_chip(gender)
    case gender
    when "M", "H" then render(ChipComponent.new(label: Hallway::GENDER_LABELS[gender], tone: GENDER_TONES[gender]))
    when :mixed then render(ChipComponent.new(label: "Mixto", tone: :amber, icon: "triangle-alert"))
    else render(ChipComponent.new(label: "Libre"))
    end
  end

  private
    def single_gender(people)
      genders = people.map(&:gender).uniq
      genders.first if genders.size == 1
    end

    def company_numbers(people)
      people.select(&:joven?).filter_map { |person| person.company&.number }.uniq.sort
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

    # Lo que las reglas no permiten y quedó así (casi siempre por un cambio a mano en una ficha).
    def room_issue(room, people)
      jovenes = people.select(&:joven?)
      return "Jóvenes con adultos" if jovenes.any? && jovenes.size < people.size
      return "Un joven solo" if jovenes.size == 1
      return "Hombres y mujeres" if jovenes.map(&:gender).uniq.size > 1
      return "Más personas que camas" if people.size > room.capacity

      "Fuera de uso, con gente" if room.purpose_fuera_de_uso? && people.any?
    end
end
