require "test_helper"

class StaffRoomListsControllerTest < ActionDispatch::IntegrationTest
  setup do
    Hallway.load_layout!
    Room.update_all(capacity: 4, purpose: Room.purposes[:auto])
    @company = Company.create!(number: 41)
    @violeta = person("Violeta Sol", "Prueba Uno", "consejero", "M", company: @company)
    @azucena = person("Azucena", "Ejemplo", "logistica", "M")
    @bruno = person("Bruno Gil", "Muestra Dos", "logistica", "H")
    @father = person("Tomás", "Modelo", "director", "H")
    @mother = person("Clara", "Inventada", "director", "M")
    @sheets = {
      "Mujeres" => [ [ "Habitación 18", nil, nil, nil, "Habitación 34" ],
                     [ "Violetta", "Prueba", "Consejera 41", nil, "x", "x", "Consejera 42" ],
                     [ "Azucena ", "Ejemplo", "Logística", nil, "Asucena", "Ejemplar", "Logística" ] ],
      "Hombres" => [ [ "Habitación 140" ], [ "bruno", "Muestrá", "Consero 43" ] ],
      "Especiales" => [ [ "Habitación 54", nil, nil, nil, "Habitación 55" ],
                        [ "Matrimonio Ficticio", nil, "Visitas", nil, "Matrimonio Modelo", nil, "Directores" ],
                        [], [ "Habitación 999" ], [ "Hno", "Supuesto", "Invitado" ] ]
    }
    sign_in_as users(:one)
  end

  test "reads every tab and finds each person, couples included" do
    rows = StaffRoomSheet.read(workbook)
    assert_equal [ "18", "34", "18", "34", "140", "54", "54", "55", "55", "999" ], rows.map(&:room)

    list = StaffRoomList.new(rows)
    assert_equal({ @violeta => "018", @azucena => "018", @bruno => "140", @father => "055", @mother => "055" },
                 list.placed.to_h { |entry| [ entry.participant, entry.room.number ] })
    assert_equal [ nil, "Asucena Ejemplar", "Matrimonio Ficticio", "Matrimonio Ficticio" ], list.doubts.map { |entry| entry.row.name }
    assert_equal [ @azucena ], list.doubts.second.candidates
    assert_equal [ "El cuarto 999 no está en el hotel" ], list.problems.map(&:problem)
  end

  test "reviewing changes nothing; applying sets the rooms, frees them and reserves the area's" do
    juan = participants(:juan).tap { |joven| joven.update_columns(room: "018") }
    other = person("Nadia", "Simulada", "logistica", "M").tap { |member| member.update_columns(room: "020") }

    assert_no_changes -> { Participant.order(:id).pluck(:room) } do
      upload
    end
    assert_response :success
    assert_select "[data-displaced='1']", text: /1 joven/
    assert_select "[data-list-others]", text: /1 persona más/
    assert_select "[data-list-reservable] input[value='054']"

    assert_difference -> { AuditLog.where(category: "cuartos").count }, 1 do
      apply(personas: { doubt_key("x") => other.id }, apartar: [ "054" ], liberar: "1")
    end
    assert_redirected_to rooms_path
    assert_equal %w[018 018 140 055 055 034], [ @violeta, @azucena, @bruno, @father, @mother, other ].map { |member| member.reload.room }
    assert_nil juan.reload.room
    assert_predicate Room.find_by!(number: "054"), :purpose_matrimonio_area?
    kept = RoomPlanner.new(keep_staff: true).call.kept_ids
    assert_empty [ @violeta, @azucena, @bruno, @father, @mother, other ].map(&:id) - kept
  end

  test "the rest of the staff keeps its room unless asked, and unresolved rows are left out" do
    other = person("Nadia", "Simulada", "logistica", "M").tap { |member| member.update_columns(room: "020") }
    upload
    apply
    assert_equal "020", other.reload.room
    assert_equal "018", @azucena.reload.room
  end

  test "a changed ficha, a repeated person or a reserved room with someone saves nothing" do
    upload
    apply(personas: { doubt_key("x") => @azucena.id })
    assert_response :unprocessable_entity
    upload
    apply(personas: { doubt_key("Matrimonio Ficticio") => participants(:maria).id }, apartar: [ "054" ])
    assert_response :unprocessable_entity
    upload
    @azucena.update_columns(room: "020")
    apply
    assert_response :unprocessable_entity
    assert_equal [ nil, "020" ], [ @violeta.reload.room, @azucena.reload.room ]
  end

  test "two people with the same name are told apart by their position, or asked" do
    twin = person("Azucena", "Ejemplo", "consejero", "M")
    list = StaffRoomList.new(StaffRoomSheet.read(workbook))
    assert_includes list.placed.map(&:participant), @azucena
    twin.update_columns(rol: Participant.rols[:logistica])
    list = StaffRoomList.new(StaffRoomSheet.read(workbook))
    assert_not_includes list.placed.map(&:participant), @azucena
    assert_equal [ @azucena, twin ].to_set, list.doubts.find { |entry| entry.row.name == "Azucena Ejemplo" }.candidates.to_set
  end

  test "whoever isn't in the app gets the bed held under their name, once however many times it's applied" do
    @sheets["Mujeres"] << [ "Habitación 20" ] << [ "Zulema", "Inexistente", "Logística" ]
    2.times do
      upload
      assert_equal "apartar", choice_for("Zulema Inexistente")
      assert_nil choice_for("Asucena Ejemplar"), "con una ficha parecida hay que decidir"
      apply(personas: { doubt_key("Asucena Ejemplar") => "" })
      assert_redirected_to rooms_path
    end
    assert_equal [ [ "Zulema Inexistente", "Logística", "M" ] ], holds_in("020")
    assert_equal [ "Por confirmar" ], holds_in("034").map(&:first)

    upload
    apply(personas: { doubt_key("Zulema") => "fuera" })
    assert_equal 1, holds_in("020").size, "un cuarto que la lista no toca conserva lo suyo"
  end

  test "an area room keeps its couple's names, or goes to whoever is chosen from the app" do
    Room.where(number: %w[054 055]).update_all(purpose: Room.purposes[:matrimonio_area])
    upload
    assert_select "[data-list-area] [data-doubt]", 4
    assert_equal @father.id, choice_for("Matrimonio Modelo · él")
    apply
    assert_redirected_to rooms_path

    assert_predicate Room.find_by!(number: "054"), :purpose_matrimonio_area?
    assert_equal [ "Matrimonio Ficticio" ] * 2, holds_in("054").map(&:first)
    assert_predicate Room.find_by!(number: "055"), :purpose_auto?
    assert_equal %w[055 055], [ @father, @mother ].map { |member| member.reload.room }
    assert_empty holds_in("055")
  end

  test "a file without rooms or broken data says so" do
    @sheets = { "Hoja" => [ [ "Nombre" ], [ "Ana" ] ] }
    upload
    assert_response :unprocessable_entity
    patch staff_room_list_path, params: { filas: "{" }
    assert_redirected_to staff_room_list_path
  end

  test "only the superadmin uses it, not even whoever orders the rooms" do
    get rooms_path
    assert_select "[data-rooms-action='lista-staff']"

    sign_in_as User.create!(email_address: "tomas@fsy.com", password: "Director1!", participant: @father)
    get rooms_path
    assert_select "[data-rooms-action='ordenar']"
    assert_select "[data-rooms-action='lista-staff']", 0
    get staff_room_list_path
    assert_response :not_found
    upload
    assert_response :not_found
    patch staff_room_list_path, params: { filas: "[]" }
    assert_response :not_found
  end

  private
    def person(first, last, rol, gender, company: nil)
      Participant.create!(first_name: first, last_name: last, rol: rol, gender: gender, age: 30, shirt_number: "m",
                          stake: "bello_horizonte", ward: "la_rotonda", company: company)
    end

    def workbook
      package = Axlsx::Package.new
      @sheets.each { |name, rows| package.workbook.add_worksheet(name: name) { |sheet| rows.each { |row| sheet.add_row(row) } } }
      path = Rails.root.join("tmp", "lista-#{SecureRandom.hex(4)}.xlsx").to_s
      package.serialize(path)
      (@paths ||= []) << path
      path
    end

    teardown { @paths&.each { |path| File.delete(path) } }

    def upload
      post staff_room_list_path, params: { file: Rack::Test::UploadedFile.new(workbook, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet") }
      @form = css_select("[data-staff-room-review]").first
    end

    def doubt_key(name)
      css_select("[data-doubt]").find { |row| row.text.include?(name == "x" ? "Sin nombre" : name) }["data-doubt"]
    end

    def choice_for(name)
      select = css_select("[data-doubt='#{doubt_key(name)}'] select").first
      select.at_css("option[selected]")&.[]("value")
    end

    def holds_in(number) = BedHold.joins(:room).where(rooms: { number: number }).ordered.map { |hold| [ hold.name, hold.note, hold.gender ] }

    def apply(**choices)
      hidden = %w[filas archivo huella].to_h { |name| [ name, @form.at_css("input[name=#{name}]")["value"] ] }
      patch staff_room_list_path, params: hidden.merge(choices)
    end
end
