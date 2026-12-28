require "test_helper"

class HotelAssignmentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    Hallway.load_layout!
    Room.update_all(capacity: 4, purpose: Room.purposes[:auto])
  end

  test "the hotel's list covers 164 rooms and 730 beds, all of them on the map" do
    assert_equal [ 164, 730 ], [ HotelAssignment.listed.size, HotelAssignment.listed.values.sum ]
    assert_equal({ 2 => 6, 4 => 84, 5 => 70, 8 => 4 }, HotelAssignment.listed.values.tally.sort.to_h)
    assert_empty HotelAssignment.listed.keys.map { |number| number.to_s.rjust(3, "0") }.reject { |number| HotelMap.current.include?(number) }
  end

  test "reviewing changes nothing and applying sets beds and rooms out of use without moving anyone" do
    juan = participants(:juan)
    juan.update_columns(room: "025")
    Room.find_by!(number: "033").update!(purpose: :fuera_de_uso)
    Room.find_by!(number: "191").update!(purpose: :coordinacion)
    sign_in_as users(:one)

    get hallways_path
    assert_select "[data-assignment-pending] a[href='#{hotel_assignment_path}']"
    assert_no_changes -> { Room.order(:id).pluck(:capacity, :purpose) } do
      get hotel_assignment_path
    end
    assert_response :success
    assert_select "[data-assignment-warnings]", text: /Cuarto 025:.*1 persona.*Cuarto 191:.*apartado.*Siguen fuera de uso:.*033/m
    assert_select "[data-assignment-hallway='A3']", text: /De 4 a 2 camas.*048, 049, 050, 051, 052, 053.*Fuera de uso.*059/m

    assert_difference -> { AuditLog.where(category: "cuartos").count }, 1 do
      post hotel_assignment_path
    end
    assert_equal [ 2, 5, 8 ], %w[048 107 151].map { |number| Room.find_by!(number: number).capacity }
    assert_equal %w[025 026 027 028 029 030 031 032 033 045 059 094 165 191 192 193 194], Room.purpose_fuera_de_uso.order(:number).pluck(:number)
    assert_equal "025", juan.reload.room

    get hotel_assignment_path
    assert_redirected_to hallways_path
    get hallways_path
    assert_select "[data-assignment-pending]", 0
  end

  test "the hotel's list leaves the area couples' rooms as they are, and counts them" do
    Room.where(number: %w[048 191]).update_all(purpose: Room.purposes[:matrimonio_area])
    assignment = HotelAssignment.new

    assert_empty assignment.changes.map { |change| change.room.number } & %w[048 191]
    assignment.apply!
    assert_equal [ [ 4, "matrimonio_area" ] ] * 2, Room.where(number: %w[048 191]).pluck(:capacity, :purpose)
    assert_equal [ 165, 736 ], [ HotelAssignment.new.rooms_after, HotelAssignment.new.beds_after ]
    assert_equal 736, HotelAssignment.new.beds_before
  end

  test "only whoever orders the rooms applies it" do
    participant = participants(:maria)
    sign_in_as User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participant)

    post hotel_assignment_path
    assert_response :redirect
    assert_equal 0, Room.purpose_fuera_de_uso.count
  end
end
