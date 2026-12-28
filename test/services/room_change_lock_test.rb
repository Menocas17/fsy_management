require "test_helper"

class RoomChangeLockTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    @hallway = Hallway.create!(name: "Candado", position: 90, new_rooms: "901", new_rooms_capacity: 3)
    @people = Array.new(6) do |index|
      Participant.create!(first_name: "Candado#{index}", last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: "M", rol: "logistica")
    end
  end

  teardown do
    Participant.where(id: @people.map(&:id)).destroy_all
    @hallway.destroy!
    # Sin transacción, los ajustes que pone test_helper quedarían guardados para las demás pruebas.
    AppSetting.destroy_all
  end

  test "several people going for the last beds at once never overfill the room" do
    statuses = @people.map do |person|
      Thread.new { ActiveRecord::Base.connection_pool.with_connection { RoomChange.apply(person: person, number: "901", from: nil).status } }
    end.map(&:value)

    assert_equal({ done: 3, full: 3 }, statuses.tally)
    assert_equal 3, Participant.where(room: "901").count
  end
end
