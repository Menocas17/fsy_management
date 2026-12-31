require "test_helper"

class BedHoldsControllerTest < ActionDispatch::IntegrationTest
  setup do
    hallway = Hallway.create!(name: "Z1", position: 1, new_rooms: "017-018", new_rooms_capacity: 2)
    @room, @area = hallway.rooms.order(:number).to_a
    @area.purpose_matrimonio_area!
    @member = Participant.create!(first_name: "Nadia", last_name: "Simulada", rol: "logistica", gender: "M", age: 30, shirt_number: "m",
                                  stake: "bello_horizonte", ward: "la_rotonda")
    sign_in_as users(:one)
  end

  test "holds a bed by hand until the room is full, and frees it" do
    assert_difference -> { AuditLog.where(category: "cuartos").count }, 2 do
      2.times { |index| hold_bed("Sin Ficha #{index}") }
    end
    assert_no_difference(-> { BedHold.count }) { hold_bed("Uno Más") }
    get room_path(@room)
    assert_select "[data-bed-hold]", 2
    get room_map_path
    assert_match "Con cama apartada: Sin Ficha 0 · Invitada, Sin Ficha 1 · Invitada", response.body

    delete bed_hold_path(BedHold.first)
    assert_equal 1, @room.bed_holds.count
  end

  test "a held bed goes to the ficha once it exists, and an area room goes back to use" do
    hold = @area.bed_holds.create!(name: "Nadia S.")
    patch assign_bed_hold_path(hold), params: { participant_id: @member.id }
    assert_redirected_to room_path(@area.number)
    assert_equal @area.number, @member.reload.room
    assert_predicate @area.reload, :purpose_auto?
    assert_not BedHold.exists?(hold.id)

    other = @room.bed_holds.create!(name: "Otra")
    patch assign_bed_hold_path(other), params: { participant_id: participants(:juan).id }
    assert BedHold.exists?(other.id), "un joven no toma una cama de adulto"
  end

  test "the names show on the map, but nobody who sees only the plan reads them" do
    @room.bed_holds.create!(name: "Sin Ficha")
    get room_map_room_path(@room.number), headers: { "Turbo-Frame" => "room_detail" }
    assert_select "[data-bed-holds]", text: /Sin Ficha/

    staff = User.create!(email_address: "nadia@fsy.com", password: "Logistica1!", participant: @member)
    CompanyReveal.open!
    CompanyReveal.close_jovenes!
    sign_in_as staff
    get room_map_room_path(@room.number), headers: { "Turbo-Frame" => "room_detail" }
    assert_select "[data-map-plan-only-note]"
    assert_no_match "Sin Ficha", response.body
    get room_map_path
    assert_response :success
    assert_no_match "Sin Ficha", response.body
  end

  test "a held bed is given from the map, which opens again on that room" do
    hold = @room.bed_holds.create!(name: "Nadia S.")
    get room_map_room_path(@room.number), headers: { "Turbo-Frame" => "room_map_detail" }
    assert_select "[data-bed-hold='#{hold.id}'] form[action='#{assign_bed_hold_path(hold)}']" do
      assert_select "option", text: /Nadia Simulada/, count: 1
      assert_select "option", text: /#{participants(:juan).full_name}/, count: 0
    end

    patch assign_bed_hold_path(hold), params: { participant_id: @member.id, volver: room_map_path(cuarto: @room.number) }
    assert_redirected_to room_map_path(cuarto: @room.number)
    assert_equal @room.number, @member.reload.room
    assert_not BedHold.exists?(hold.id)
  end

  test "the rooms report lists the names" do
    @room.bed_holds.create!(name: "Sin Ficha")
    @area.bed_holds.create!(name: "Del Área")
    rows = nil
    report = RoomsReport.new
    report.define_singleton_method(:table) { |pdf, headers, body, **options| rows ||= body; super(pdf, headers, body, **options) }
    report.render
    assert_equal [ [ "017", "Sin Ficha (apartada)" ], [ "018", "Del Área" ] ], rows.map { |row| row.values_at(0, 2) }
  end

  test "only the superadmin manages them" do
    director = Participant.create!(first_name: "Tomás", last_name: "Modelo", rol: "director", gender: "H", age: 50, shirt_number: "m",
                                   stake: "bello_horizonte", ward: "la_rotonda")
    hold = @room.bed_holds.create!(name: "Sin Ficha")
    sign_in_as User.create!(email_address: "tomas@fsy.com", password: "Director1!", participant: director)
    get room_path(@room)
    assert_select "[data-bed-holds]", text: /Sin Ficha/
    assert_select "[data-manage-holds]", 0
    get room_map_room_path(@room.number), headers: { "Turbo-Frame" => "room_map_detail" }
    assert_select "[data-bed-holds]", text: /Sin Ficha/
    assert_select "[data-bed-holds] form", 0
    hold_bed("Otro")
    assert_response :not_found
    patch assign_bed_hold_path(hold), params: { participant_id: @member.id }
    assert_response :not_found
    delete bed_hold_path(hold)
    assert_response :not_found
    assert_equal 1, BedHold.count
  end

  private
    def hold_bed(name)
      post bed_holds_path, params: { cuarto: @room.number, bed_hold: { name: name, note: "Invitada", gender: "M" } }
    end
end
