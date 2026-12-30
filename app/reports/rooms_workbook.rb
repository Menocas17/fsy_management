require "caxlsx"

class RoomsWorkbook
  CONTENT_TYPE = ExpensesWorkbook::CONTENT_TYPE
  SHEETS = { "M" => "Mujeres", "H" => "Hombres", nil => "Especiales" }.freeze
  COUPLE_PURPOSES = %w[matrimonio_area direccion logistica].freeze
  POSITIONS = {
    "director" => { "M" => "Directora", "H" => "Director" }, "coordinador" => { "M" => "Coordinadora", "H" => "Coordinador" },
    "auxiliar" => { "M" => "CA", "H" => "CA" }, "consejero" => { "M" => "Consejera", "H" => "Consejero" },
    "consejero_asistente" => { "M" => "Asistente", "H" => "Asistente" }, "director_logistica" => { "M" => "D. Logística", "H" => "D. Logística" }
  }.freeze
  PER_ROW = 4
  BLOCK = 3
  ROW_HEIGHT = 21
  ROWS_PER_PAGE = 41
  LANDSCAPE = { page_setup: { orientation: :landscape, scale: 55 }, page_margins: { left: 0.4, right: 0.4, top: 0.4, bottom: 0.4 } }.freeze

  Block = Struct.new(:number, :gender, :lines, keyword_init: true)

  def filename
    "cuartos-#{Date.current.strftime('%Y-%m-%d')}.xlsx"
  end

  def render
    package = Axlsx::Package.new
    book = package.workbook
    border = { style: :thin, color: "000000" }
    centered = { horizontal: :center, vertical: :center, shrink_to_fit: true }
    @cell = book.styles.add_style(sz: 14, alignment: centered, border: border)
    @heading = book.styles.add_style(sz: 14, b: true, bg_color: "E9EDF3", alignment: centered, border: border)

    by_gender = blocks.group_by(&:gender)
    SHEETS.each { |gender, name| rooms_sheet(book, name, by_gender.fetch(gender, [])) }
    without_room_sheet(book) if without_room.any?
    package.to_stream.read
  end

  private
    def rooms_sheet(book, name, blocks)
      book.add_worksheet(name: name, **LANDSCAPE) do |sheet|
        add_line(sheet, [ "Todavía no hay cuartos aquí" ]) if blocks.empty?
        on_page = 0
        blocks.each_slice(PER_ROW) do |group|
          height = group.map { |block| block.lines.size }.max + 1
          if on_page.positive? && on_page + height > ROWS_PER_PAGE
            sheet.add_page_break("A#{sheet.rows.size + 1}")
            on_page = 0
          end
          add_group(sheet, group, height)
          on_page += height + 1
        end
        sheet.column_widths(*([ 15, 16, 19, 2 ] * PER_ROW)[0...-1])
      end
    end

    def add_group(sheet, group, height)
      top = sheet.rows.size
      height.times do |line|
        cells = group.flat_map { |block| [ *(line.zero? ? [ "Habitación #{block.number}", nil, nil ] : block.lines[line - 1] || [ nil ] * BLOCK), nil ] }
        styles = group.flat_map { |block| [ *[ line.zero? ? @heading : (@cell if line <= block.lines.size) ] * BLOCK, nil ] }
        add_line(sheet, cells, styles)
      end
      group.each_with_index do |block, index|
        first = index * (BLOCK + 1)
        merge(sheet, first, first + 2, top)
        block.lines.each_with_index { |line, row| merge(sheet, first, first + 1, top + 1 + row) if line.first && line[1].nil? }
      end
      add_line(sheet, [])
    end

    def add_line(sheet, cells, styles = nil)
      sheet.add_row(cells, style: styles, types: [ :string ] * cells.size, height: ROW_HEIGHT, escape_formulas: true)
    end

    def merge(sheet, first, last, row)
      sheet.merge_cells("#{Axlsx.cell_r(first, row)}:#{Axlsx.cell_r(last, row)}")
    end

    def without_room_sheet(book)
      book.add_worksheet(name: "Sin cuarto", page_setup: { fit_to_width: 1, fit_to_height: 0 }) do |sheet|
        add_line(sheet, [ "Nombre", "Apellido", "Puesto", "Género" ], [ @heading ] * 4)
        without_room.each do |person|
          add_line(sheet, [ person.first_name, person.last_name, position(person), { "M" => "Mujer", "H" => "Hombre" }[person.gender] ], [ @cell ] * 4)
        end
        sheet.column_widths 24, 24, 28, 14
      end
    end

    def blocks
      sleeping = Participant.includes(:company).where.not(room: [ nil, "" ]).order(:first_name, :last_name).group_by(&:room)
      hotel = Room.includes(:bed_holds).index_by(&:number)
      used = sleeping.keys | hotel.values.select { |room| room.purpose_matrimonio_area? || room.bed_holds.any? }.map(&:number)
      used.sort_by { |number| [ number.to_i, number ] }.map { |number| block(number, sleeping.fetch(number, []), hotel[number]) }
    end

    def block(number, people, room)
      people = people.sort_by { |person| [ person.company&.number || Float::INFINITY, person.first_name.to_s ] }
      holds = room ? room.bed_holds.to_a : []
      area = room&.purpose_matrimonio_area?
      lines = people.map { |person| [ person.first_name, person.last_name, position(person) ] } +
              holds.map { |hold| [ hold.name, nil, hold.note || (area ? Room::PURPOSE_LABELS["matrimonio_area"] : "Cama apartada") ] }.uniq
      lines << [ Room::PURPOSE_LABELS["matrimonio_area"], nil, nil ] if lines.empty?
      free = room.nil? || COUPLE_PURPOSES.include?(room.purpose) ? 0 : room.capacity - people.size - holds.size
      lines += [ [ nil ] * BLOCK ] * free if free.positive?
      genders = (people.map(&:gender) + holds.filter_map(&:gender)).uniq
      special = COUPLE_PURPOSES.include?(room&.purpose) || genders.size != 1
      Block.new(number: number, gender: (genders.first unless special), lines: lines)
    end

    def position(person)
      company = person.company
      return company ? company.name : "Sin compañía" if person.joven?

      [ POSITIONS.dig(person.rol, person.gender) || person.role_label, (company&.number if person.consejero?) ].compact.join(" ")
    end

    def without_room
      @without_room ||= Participant.coming.includes(:company).where(room: [ nil, "" ]).order(:gender, :first_name, :last_name).to_a
    end
end
