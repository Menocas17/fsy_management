class StaffRoomSheet
  class UnreadableFile < StandardError; end

  Row = Struct.new(:key, :room, :first_name, :last_name, :position, :gender, :couple, keyword_init: true) do
    def name = [ ("Matrimonio" if couple), first_name, last_name ].compact_blank.join(" ").presence
  end

  ROOM = /\A(?:habitacion|cuarto)\s*(?:n[o.º°]*\s*)?([a-z]*\d+[a-z]*)\z/
  COUPLE = /\Amatrimonio\s+(?=\S)/i
  TITLES = %w[hno hna hermano hermana].freeze
  BLANKS = %w[x xx - ?].freeze
  WIDTH = 3

  def self.read(file)
    new(file).rows
  end

  def initialize(file)
    @file = file
  end

  def rows
    found = book.sheets.flat_map { |name| sheet_rows(book.sheet(name), gender_of(name)) }
    raise UnreadableFile, "No encontré ningún título «Habitación 17» en el archivo. Cada cuarto lleva su título y debajo sus personas: nombre, apellido y puesto." if found.empty?

    found.each_with_index { |row, index| row.key = index.to_s }
  end

  private
    def book
      @book ||= Roo::Spreadsheet.open(@file.respond_to?(:tempfile) ? @file.tempfile.path : @file.to_s, extension: :xlsx)
    rescue StandardError => error
      raise UnreadableFile, "No se pudo leer el archivo (#{error.class}). Sube el Excel en .xlsx."
    end

    def gender_of(sheet_name)
      { "mujeres" => "M", "hombres" => "H" }[normalize(sheet_name)]
    end

    def sheet_rows(sheet, gender)
      return [] unless sheet.first_row

      open_rooms = {}
      (sheet.first_row..sheet.last_row).flat_map do |line|
        cells = sheet.row(line).map { |cell| cell.to_s.squish }
        cells.each_with_index { |cell, column| (number = normalize(cell)[ROOM, 1]) && open_rooms[column] = number }
        open_rooms.flat_map do |column, number|
          next [] if normalize(cells[column]).match?(ROOM)

          following = open_rooms.keys.select { |other| other > column }.min
          people(cells[column...[ column + WIDTH, following ].compact.min], number, gender)
        end
      end
    end

    def people(cells, room, gender)
      first, last, position = Array.new(WIDTH) { |index| cells[index].to_s }
      return [] if [ first, last, position ].all? { |cell| blank?(cell) }

      if first.match?(COUPLE)
        surname = [ first.sub(COUPLE, ""), last ].reject { |cell| blank?(cell) }.join(" ")
        return %w[H M].map { |own| Row.new(room: room, last_name: surname, position: position, gender: own, couple: true) }
      end

      first = "" if blank?(first) || TITLES.include?(normalize(first).delete("."))
      last = "" if blank?(last)
      [ Row.new(room: room, first_name: first, last_name: last, position: (position unless blank?(position)), gender: gender, couple: false) ]
    end

    def blank?(cell) = cell.blank? || BLANKS.include?(normalize(cell))

    def normalize(text) = ImportRowEvaluator.normalize(text)
end
