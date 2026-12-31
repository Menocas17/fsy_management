require "test_helper"

class RoomsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 3)
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
    Hallway.create!(name: "A2", position: 2, new_rooms: "021-024", new_rooms_capacity: 4)
    @girls = Array.new(3) { |index| person("Ana#{index}", "joven", "M", company: @company, room: "018") }
    @boy = person("Pedro", "joven", "H", company: @company, room: "021")
    @counselor = person("Carla", "consejero", "M")
    @director = person("Dir", "director", "H")
    @logistics_director = person("Lore", "director_logistica", "M")
  end

  test "the staff sees what the map doesn't show: figures, rooms to review and who has no room" do
    sign_in_as account(@counselor)

    get rooms_path
    assert_response :success
    assert_select "[data-figure=ocupadas]", text: "4/32"
    assert_select "[data-room-tile]", 0
    assert_select "[data-rooms-view=resumen][aria-current=page]"
    assert_select "[data-rooms-view=mapa]"
    assert_select "[data-room-issues]", text: /Un joven solo/
    assert_select "[data-without-room]", text: /Carla/
    assert_select "nav a[href='#{rooms_path}']", text: /Cuartos/
    assert_select "[data-rooms-action=ordenar]", 0, "un consejero no ordena los cuartos"

    get room_path("018")
    assert_response :success
    assert_select "[data-room-occupants] li", 3
  end

  test "the summary lists each room with free beds, by who sleeps there" do
    Room.find_by!(number: "019").purpose_fuera_de_uso!
    Room.find_by!(number: "020").purpose_matrimonio_area!
    Room.find_by!(number: "021").bed_holds.create!(name: "Sin Ficha", gender: "H")
    Room.find_by!(number: "022").update!(capacity: 1)
    @director.update!(room: "022")
    sign_in_as account(@counselor)

    get rooms_path
    assert_select "[data-free-beds] h2", text: /Camas libres · 15/
    assert_select "[data-free-beds-group='En cuartos de mujeres'] [data-free-room]", count: 1, text: /018.*1 cama libre de 4.*Pasillo A1 · Jóvenes/m
    assert_select "[data-free-beds-group='En cuartos de hombres'] [data-free-room]", count: 1, text: /021.*2 camas libres de 4/m
    assert_equal %w[017 023 024], css_select("[data-free-beds-group='Cuartos vacíos'] [data-free-room]").map { |row| row["data-free-room"] }
    assert_select "[data-free-room='018'][href='#{room_map_path(cuarto: "018")}']"
  end

  test "with everyone in a room and nothing to review the page says so" do
    @boy.update!(room: nil, event_attendance: "no_asistira")
    @counselor.update!(room: "017")
    @director.update!(room: "022")
    @logistics_director.update!(room: "022")
    Participant.where(room: [ nil, "" ]).where.not(id: @boy.id).destroy_all
    sign_in_as account(@counselor)

    get rooms_path
    assert_select "[data-room-issues], [data-without-room], [data-other-rooms]", 0
    assert_select "[data-empty-state=rooms-settled]"
  end

  test "an area couple's room counts as full everywhere and is flagged if someone from the app has it" do
    Room.find_by!(number: "020").update!(purpose: :matrimonio_area)
    sign_in_as account(@logistics_director)

    get rooms_path
    assert_select "[data-figure=ocupadas]", text: "8/32"
    assert_select "[data-room-issues]", text: /020/, count: 0
    get room_path("020")
    assert_select "[data-room='020']", text: /4 de 4 camas.*Apartado: Matrimonio área/m
    get room_map_path(cuarto: "020")
    assert_select "polygon[data-room='020'][data-state=staff]"
    assert_select "[data-map-detail='020']", text: /4 de 4 camas.*no está en la app/m
    get edit_hallway_path(Hallway.find_by!(name: "A1"))
    assert_select "[data-room-row='020'] option[selected]", text: "Matrimonio área"
    get room_plan_path
    assert_select "polygon[data-room='020'][data-state=staff][aria-label*='4 de 4 camas']"

    Room.find_by!(number: "018").update!(purpose: :matrimonio_area)
    get rooms_path
    assert_select "[data-room-issues]", text: /018.*Apartado para el área, con gente/m
  end

  test "jovenes don't open the rooms board" do
    sign_in_as account(@girls.first)

    get rooms_path
    assert_redirected_to dashboard_path
  end

  test "a counselor can't order the rooms" do
    sign_in_as account(@counselor)

    get room_plan_path
    assert_redirected_to rooms_path
    post room_plan_path
    assert_redirected_to rooms_path
    assert_equal "018", @girls.first.reload.room
  end

  test "who is left without a bed shows as a list of cards, one per person" do
    16.times { |index| person("Extra#{index}", "joven", "M", company: @company) }
    sign_in_as account(@director)

    get room_plan_path
    assert_select "[data-unplaced]", text: /Sin cama/
    assert_select "[data-unplaced-person]", minimum: 1
  end

  test "the preview counts everybody: the total is those with a bed plus those without one" do
    20.times { |index| person("Extra#{index}", "joven", "M", company: @company) }
    3.times { |index| person("Log#{index}", "logistica", "H") }
    sign_in_as account(@director)

    get room_plan_path
    rows = css_select("[data-headcount-row]").to_h { |row| [ row["data-headcount-row"], row.css("td").map { |cell| cell.text.to_i } ] }
    rows.each { |label, (total, housed, missing)| assert_equal total, housed + missing, label }
    assert_equal Participant.count, rows["Todos"].first
    assert_equal rows["Todos"].first, rows.except("Todos").values.sum(&:first)
    assert_equal css_select("[data-unplaced-person]").size, rows["Todos"].last
    assert_select "[data-headcount-beds]", text: /32 camas/
  end

  test "the director previews a plan, reorders and applies it" do
    sign_in_as account(@director)

    get room_plan_path
    assert_response :success
    assert_select "[data-rooms-action=reordenar]"
    assert_select "[data-hotel-map-preview-value=true] polygon[data-hallway=A1]", 4
    fingerprint = css_select("input[name=huella]").first["value"]

    assert_difference -> { AuditLog.where(category: "cuartos").count } do
      post room_plan_path, params: { semilla: "", huella: fingerprint }
    end
    assert_redirected_to rooms_path
    assert @girls.map { |girl| girl.reload.room }.uniq.one?, "las tres juntas"
    assert_not_equal @boy.reload.room, @girls.first.room
    assert @counselor.reload.room.present?
  end

  test "the preview paints the proposal on the hotel map, with who would sleep in each room and the filters" do
    @counselor.update!(company: @company)
    sign_in_as account(@director)

    get room_plan_path(filtro: "compania-#{@company.number}")
    planned = css_select("template[data-plan-room]").to_h { |room| [ room["data-plan-room"], room.css("[data-plan-person]").map { |item| item["data-plan-person"] } ] }
    girls = planned.find { |_, people| people.include?(@girls.first.id) }.first
    assert_equal @girls.map(&:id).sort, planned[girls].sort
    counselor = planned.find { |_, people| people.include?(@counselor.id) }.first

    assert_select "polygon[data-room='#{girls}'][data-state=M]"
    assert_select "polygon[data-room='#{counselor}'][data-state=staff]"
    highlighted = css_select("polygon[data-filters~='compania-#{@company.number}']").map { |room| room["data-room"] }
    assert_includes highlighted, girls
    assert_includes highlighted, counselor
    assert_select "[data-hotel-map-filter-value='compania-#{@company.number}']"
    assert_select "[data-hotel-map-target=filterRole] option[value='rol-consejero']"
    assert_select "[data-room-tile]", 0
  end

  test "with «Staff en sus cuartos» the plan moves only the jovenes and keeps every staff room" do
    @counselor.update!(room: "Casa de huéspedes")
    sign_in_as account(@director)

    get room_plan_path(staff_fijo: "1")
    assert_select "a[aria-current], a", text: /Staff en sus cuartos/
    assert_select "input[name=staff_fijo][value='1']"
    fingerprint = css_select("input[name=huella]").first["value"]

    post room_plan_path, params: { staff_fijo: "1", huella: fingerprint }
    assert_redirected_to rooms_path
    assert_equal "Casa de huéspedes", @counselor.reload.room
    assert @girls.map { |girl| girl.reload.room }.uniq.one?
    assert_match(/el staff se quedó en sus cuartos/, AuditLog.where(category: "cuartos").last.summary)
  end

  test "a plan that changed since the preview is shown again instead of applied" do
    sign_in_as account(@logistics_director)

    post room_plan_path, params: { semilla: "5", huella: "vieja" }
    assert_redirected_to room_plan_path(semilla: 5)
    assert_equal "021", @boy.reload.room
  end

  test "the hotel is configured by hallways and rooms" do
    Hallway.destroy_all
    sign_in_as account(@director)

    post load_layout_hallways_path
    assert_redirected_to hallways_path
    assert_equal [ 164, 730 ], Room.where.not(purpose: :fuera_de_uso).pick(Arel.sql("count(*)"), Arel.sql("sum(capacity)"))
    assert Hallway.find_by!(name: "A1").long?
    assert_equal "017", Hallway.find_by!(name: "A1").rooms.first.number

    hallway = Hallway.find_by!(name: "C3")
    room = hallway.rooms.first
    patch hallway_path(hallway), params: { hallway: { gender: "H", new_rooms: "300",
                                                     rooms_attributes: { "0" => { id: room.id, capacity: "5", purpose: "coordinacion" } } } }
    assert_redirected_to hallways_path
    assert hallway.reload.for_H?
    assert_equal [ [ "164", 5, "coordinacion" ], [ "165", 4, "fuera_de_uso" ], [ "300", 4, "auto" ] ], hallway.rooms.map { |r| [ r.number, r.capacity, r.purpose ] }
    assert_match "C3", AuditLog.where(category: "cuartos").last.summary

    get edit_hallway_path(hallway)
    assert_response :success
  end

  test "the company profile paints each room by gender" do
    sign_in_as account(@counselor)

    get company_path(@company)
    assert_response :success
    assert_select "a[data-room='018'][data-room-gender=M]", text: /3 jóv/
    assert_select "a[data-room='021'][data-room-gender=H]"
  end

  private
    def person(name, rol, gender, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30, stake: "bello_horizonte",
                          ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, **attrs)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
