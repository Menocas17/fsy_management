require "test_helper"

class RoomChangeTest < ActiveSupport::TestCase
  setup do
    @company = Company.create!(number: 5)
    @women = Hallway.create!(name: "A1", position: 1, gender: "M", new_rooms: "101-104", new_rooms_capacity: 2)
    @men = Hallway.create!(name: "B1", position: 2, new_rooms: "201-203", new_rooms_capacity: 3)
    @ana, @berta = %w[Ana Berta].map { |name| person(name, "joven", "M", room: "101") }
    @carla, @diana = %w[Carla Diana].map { |name| person(name, "joven", "M", room: "102") }
    @eva = person("Eva", "joven", "M", room: "103")
  end

  test "moves to a free bed when nothing breaks" do
    lone = @eva
    other = person("Fabi", "joven", "M")

    result = apply(other, "103")
    assert_equal :done, result.status
    assert_equal "103", other.reload.room
    assert_equal "Puso a Fabi Prueba en el cuarto 103", result.change.summary
    assert_equal "103", lone.reload.room
  end

  test "a bed held under a name is taken" do
    hold(Room.find_by!(number: "103"), "M")
    assert_equal :full, apply(person("Fabi", "joven", "M"), "103").status
    assert_not RoomChangeOptions.new(person: person("Gina", "joven", "M")).suggestions.map { |option| option.room.number }.include?("103")
  end

  test "a full room only takes a swap" do
    assert_equal :full, apply(@eva, "101").status
    assert_equal "103", @eva.reload.room

    result = apply(@ana, "102", partner: @carla)
    assert_equal :done, result.status
    assert_equal [ "102", "101" ], [ @ana.reload.room, @carla.reload.room ]
    assert_equal "Intercambió a Ana Prueba (cuarto 101) con Carla Prueba (cuarto 102)", result.change.summary
  end

  test "leaving a joven alone needs permission, and the permission is only for those warnings" do
    result = apply(@ana, "103")
    assert_equal :needs_permission, result.status
    assert_equal [ [ "Cuarto 101", "Un joven solo" ] ], result.change.alerts.map { |alert| [ alert.place, alert.text ] }
    assert_equal "101", @ana.reload.room

    assert_equal :needs_permission, apply(@ana, "103", permission: "otra").status
    assert_equal :done, apply(@ana, "103", permission: result.change.digest).status
    assert_match(/con permiso a pesar de: Cuarto 101: Un joven solo/, result.change.summary)
  end

  test "a swap checks both rooms" do
    pedro, pablo = %w[Pedro Pablo].map { |name| person(name, "joven", "H", room: "201") }

    texts = apply(@ana, "201", partner: pedro).change.alerts.map { |alert| "#{alert.place}: #{alert.text}" }
    assert_includes texts, "Cuarto 201: Hombres y mujeres"
    assert_includes texts, "Cuarto 101: Hombres y mujeres"
    assert_includes texts, "Cuarto 101: Pedro Prueba queda en un pasillo de mujeres"
    assert_equal "201", pablo.reload.room
  end

  test "whoever has no room takes the bed and the other is left without one, said before" do
    fabi = person("Fabi", "joven", "M")
    result = apply(fabi, "101", partner: @ana)
    assert_equal [ "Ana Prueba se queda sin cuarto" ], result.change.alerts.map(&:text)

    apply(fabi, "101", partner: @ana, permission: result.change.digest)
    assert_nil @ana.reload.room
    assert_equal "101", fabi.reload.room
  end

  test "staff of both genders in a room is warned, a couple isn't" do
    person("Carlos", "consejero", "H", room: "201")
    assert_equal [ "Hombres y mujeres del staff" ], apply(person("Clara", "consejero", "M"), "201").change.alerts.map(&:text)

    person("Dario", "director", "H", room: "202")
    assert_equal :done, apply(person("Dora", "director", "M"), "202").status
  end

  test "a conditional rule that stops being met needs permission, and one already broken elsewhere doesn't count" do
    rule = RoomCondition.create!(kind: :lugar, strength: :obligatoria, who: [ { field: "edad", op: "menor", value: "16" } ],
                                 place: [ { field: "cuarto", op: "es_uno_de", value: "101, 102" } ])
    fabi = person("Fabi", "joven", "M", age: 15)
    result = apply(fabi, "103")
    assert_equal :needs_permission, result.status
    assert_equal [ [ rule, [ fabi ] ] ], result.change.broken_conditions.map { |broken| [ broken.condition, broken.people ] }

    rule.update!(active: false)
    assert_equal :done, apply(fabi, "103").status
  end

  test "the special rules are only told to whoever may see them" do
    rule = RoomRule.create!(participant: @ana, other: @carla, kind: :separados)
    change = RoomChange.new(person: @ana, room: Room.find_by!(number: "102"), partner: @diana, special_rules: true)
    assert_equal [ rule.number ], change.broken_special_rules
    assert_no_match(/especial/, change.summary)

    assert_equal :done, apply(@ana, "102", partner: @diana).status
  end

  test "what changed meanwhile isn't overwritten" do
    @eva.update_columns(room: "104")
    assert_equal :stale, apply(@eva, "102", from: "103", partner: @carla).status
    assert_equal :stale, apply(@ana, "103", partner: @carla).status, "Carla ya no está en el 103"
    assert_equal :stale, apply(@ana, "999").status
    assert_equal :stale, apply(@ana, "101").status
  end

  test "a room held for an area couple takes nobody, neither by moving nor by swapping" do
    Room.find_by!(number: "104").update!(purpose: :matrimonio_area)
    assert_equal :held, apply(@eva, "104").status

    Room.find_by!(number: "101").update!(purpose: :matrimonio_area)
    assert_equal :held, apply(@carla, "101", partner: @ana).status
    result = apply(@ana, "102", partner: @carla)
    assert_equal [ :held, "101" ], [ result.status, result.change.held_room.number ], "Carla entraría al 101"
    assert_equal %w[101 102], [ @ana.reload.room, @carla.reload.room ]

    leaving = apply(@ana, "103")
    assert_equal [ "Un joven solo" ], leaving.change.alerts.map(&:text)
    assert_equal :done, apply(@ana, "103", permission: leaving.change.digest).status, "quien quedó ahí sí puede salir"
    assert_not_includes RoomChangeOptions.new(person: @berta).suggestions.map { |option| option.room.number }, "104"
  end

  test "suggestions are rooms with a free bed for that person" do
    person("Pedro", "joven", "H", room: "201")
    fabi = person("Fabi", "joven", "M")
    assert_equal %w[103], RoomChangeOptions.new(person: fabi).suggestions.map { |option| option.room.number }
    assert_equal %w[101], RoomChangeOptions.new(person: fabi, query: "101").rooms.map { |option| option.room.number }
    assert_equal [ @berta ], RoomChangeOptions.new(person: fabi, query: "bertá").people.map(&:person)
    assert_empty RoomChangeOptions.new(person: @ana, query: "Berta").people, "ya comparten cuarto"
  end

  private
    def hold(room, gender) = room.bed_holds.create!(name: "Sin Ficha", gender: gender)

    def apply(who, number, from: who.room, **options)
      RoomChange.apply(person: who, number: number, from: from, **options)
    end

    def person(name, rol, gender, age: rol == "joven" ? 16 : 30, **attrs)
      Participant.create!(first_name: name, last_name: "Prueba", age: age, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, company: (@company if rol == "joven"), **attrs)
    end
end
