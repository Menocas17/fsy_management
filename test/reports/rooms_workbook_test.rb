require "test_helper"

class RoomsWorkbookTest < ActiveSupport::TestCase
  setup do
    hallway = Hallway.create!(name: "Z1", position: 1, new_rooms: "017-021", new_rooms_capacity: 4)
    @women, @men, @couple, @area, @empty = hallway.rooms.order(:number).to_a
    @couple.purpose_direccion!
    @area.purpose_matrimonio_area!
    @company = Company.create!(number: 7)
  end

  test "each room is a block on its sheet: women, men and the special ones" do
    person("Rosa", "consejero", "M", @women, company: @company)
    person("Inés", "auxiliar", "M", @women)
    @women.bed_holds.create!(name: "Sin Ficha")
    person("Pedro", "joven", "H", @men, company: @company)
    person("Tomás", "director", "H", @couple)
    person("Marta", "director", "M", @couple)
    2.times { @area.bed_holds.create!(name: "Matrimonio Modelo", note: "Registro") }
    person("Eva", "logistica", "M", nil)

    book = read
    assert_equal [ "Mujeres", "Hombres", "Especiales", "Sin cuarto" ], book.sheets
    assert_equal [ [ "Habitación 017", nil, nil ], [ "Rosa", "Prueba", "Consejera 7" ], [ "Inés", "Prueba", "CA" ],
                   [ "Sin Ficha", nil, "Cama apartada" ] ], block(book, "Mujeres")
    assert_equal [ [ "Habitación 018", nil, nil ], [ "Pedro", "Prueba", "Compañía 7" ] ], block(book, "Hombres")
    assert_equal [ [ "Habitación 019", nil, nil ], [ "Marta", "Prueba", "Directora" ], [ "Tomás", "Prueba", "Director" ] ], block(book, "Especiales")
    assert_equal [ [ "Habitación 020", nil, nil ], [ "Matrimonio Modelo", nil, "Registro" ] ], block(book, "Especiales", 4)
    assert_includes book.sheet("Sin cuarto").to_a.map(&:first), "Eva"
    assert_no_match(/021/, book.sheets.flat_map { |name| book.sheet(name).to_a }.join(" "), "a room nobody sleeps in isn't listed")
  end

  test "a room with men and women goes with the special ones, and a name never becomes a formula" do
    person("=1+1", "consejero", "H", @men)
    person("Rosa", "consejero", "M", @men)

    book = read
    assert_equal "Habitación 018", block(book, "Especiales").first.first
    assert_includes block(book, "Especiales").map(&:first), "=1+1"
    assert_nil book.formula(2, 1, "Especiales")
    assert_nil book.formula(3, 1, "Especiales")
  end

  private
    def person(name, rol, gender, room, company: nil)
      Participant.create!(first_name: name, last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, room: room&.number, company: company)
    end

    def read
      file = Tempfile.new([ "cuartos", ".xlsx" ], binmode: true)
      file.write(RoomsWorkbook.new.render)
      file.flush
      Roo::Excelx.new(file.path)
    end

    def block(book, sheet, column = 0)
      book.sheet(sheet).to_a.map { |row| Array.new(3) { |index| row[column + index].presence } }.take_while(&:any?)
    end
end
