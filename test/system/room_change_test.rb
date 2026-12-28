require "application_system_test_case"

class RoomChangeSystemTest < ApplicationSystemTestCase
  setup do
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 2)
    @ana, @berta = %w[Ana Berta].map { |name| person(name, "018") }
    @carla, @diana = %w[Carla Diana].map { |name| person(name, "019") }
  end

  test "swaps from the room and moves with the explicit permission" do
    sign_in_as(users(:one))
    visit room_path("018")

    find("[data-room-change-open='#{@ana.id}']").click
    within("[data-room-change-dialog]") do
      fill_in "Buscar a qué cuarto o con quién", with: "019"
      click_on "Intercambiar a Ana Prueba con Carla Prueba"
    end
    assert_text "Ana Prueba pasó al cuarto 019 y Carla Prueba al 018."
    assert_no_selector "[data-room-change-dialog][open]"
    assert_selector "[data-room-occupants]", text: "Carla Prueba"
    assert_no_selector "[data-room-occupants]", text: "Ana Prueba"

    find("[data-room-change-open='#{@berta.id}']").click
    within("[data-room-change-dialog]") do
      fill_in "Buscar a qué cuarto o con quién", with: "020"
      click_on "Mover a Berta Prueba al cuarto 020"
      assert_selector "[data-room-change-alert]", count: 2
      click_on "Mover"
      assert_selector "[data-room-change-review]"
      assert_equal "018", @berta.reload.room

      check "Entiendo, hacer el cambio de todos modos"
      click_on "Mover"
    end
    assert_no_selector "[data-room-occupants]", text: "Berta Prueba"
    assert_equal "020", @berta.reload.room
  end

  private
    def person(name, room)
      Participant.create!(first_name: name, last_name: "Prueba", age: 15, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: "M", rol: "joven", room: room)
    end
end
