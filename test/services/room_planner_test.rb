require "test_helper"

class RoomPlannerTest < ActiveSupport::TestCase
  setup do
    @companies = (1..4).map { |number| Company.create!(number: number) }
  end

  test "women and men sleep in their own hallways, jovenes only with jovenes, nobody alone, within capacity" do
    hallways("A" => "01-08", "B" => "09-16")
    people = jovenes(@companies, "M", 5) + jovenes(@companies, "H", 5) + counselors("M", 2) + counselors("H", 2)

    plan = RoomPlanner.new(seed: 3, people: people).call

    assert_empty plan.unplaced
    assert_equal people.size, plan.placed_count
    plan.slots.each_value do |slot|
      assert slot.occupants.size <= slot.room.capacity, "cuarto #{slot.room.number} sobre su capacidad"
      assert_equal [ slot.gender ], slot.occupants.map(&:gender).uniq, "cuarto #{slot.room.number} mezcla géneros"
      if slot.kind == :jovenes
        assert slot.occupants.all?(&:joven?), "un adulto en el cuarto de jóvenes #{slot.room.number}"
        assert slot.occupants.size >= 2, "un joven solo en el cuarto #{slot.room.number}"
      else
        assert slot.occupants.none?(&:joven?), "un joven en el cuarto de staff #{slot.room.number}"
      end
    end
    halls = plan.slots.values.group_by { |slot| slot.hallway.name }.transform_values { |slots| slots.map(&:gender).uniq }
    assert_equal({ "A" => [ "M" ], "B" => [ "H" ] }, halls, "mujeres primero, en el primer pasillo")
  end

  test "every hallway with jovenes gets a counselors room at its start, and a long one also at its end" do
    hallways("A" => "01-12")
    Hallway.find_by!(name: "A").update!(long: true)
    plan = RoomPlanner.new(people: jovenes(@companies, "M", 6) + counselors("M", 4)).call

    staff_rooms = plan.slots.values.select { |slot| slot.kind == :consejeros }.map { |slot| slot.room.number }
    assert_equal %w[01 12], staff_rooms.sort
    assert_equal 4, plan.slots.values.select { |slot| slot.kind == :consejeros }.sum { |slot| slot.occupants.size }
  end

  test "each company keeps its own rooms when there are beds to spare" do
    hallways("A" => "01-12")
    plan = RoomPlanner.new(seed: 9, people: jovenes(@companies, "M", 6) + counselors("M", 1)).call

    assert_equal 0, plan.mixed_rooms
    by_company = plan.jovenes_slots.flat_map { |slot| slot.occupants.map { |person| [ person.company_id, slot.room.number ] } }
                     .group_by(&:first).transform_values { |pairs| pairs.map(&:last).uniq.size }
    assert by_company.values.all? { |rooms| rooms == 2 }, "6 jóvenes en cuartos de 4 van en dos cuartos (3 y 3 o 4 y 2)"
  end

  test "a counselor sleeps in the hallway where most of their company is" do
    hallways("A" => "01-05", "B" => "06-10")
    first, last = @companies.first, @companies.last
    counselor_first = counselor("M", company: first)
    counselor_last = counselor("M", company: last)
    plan = RoomPlanner.new(people: jovenes([ first ], "M", 16) + jovenes([ last ], "M", 16) + [ counselor_last, counselor_first ]).call

    hall_of = ->(person) { plan.slots.values.find { |slot| slot.occupants.include?(person) }.hallway.name }
    assert_equal "A", hall_of.(counselor_first)
    assert_equal "B", hall_of.(counselor_last)
  end

  test "the same seed gives the same plan and another seed reorders" do
    hallways("A" => "01-10", "B" => "11-20")
    people = jovenes(@companies, "M", 7) + jovenes(@companies, "H", 7) + counselors("M", 2) + counselors("H", 2)

    first = RoomPlanner.new(seed: 11, people: people).call.assignments
    assert_equal first, RoomPlanner.new(seed: 11, people: people).call.assignments
    others = [ 12, 13, 14 ].map { |seed| RoomPlanner.new(seed: seed, people: people).call.assignments }
    assert others.any? { |assignments| assignments != first }
  end

  test "when the men's hallway is short they take the last rooms of the women's, flagged" do
    hallways("A" => "01-06", "B" => "07-09")
    Hallway.find_by!(name: "A").update!(gender: "M")
    Hallway.find_by!(name: "B").update!(gender: "H")
    plan = RoomPlanner.new(people: jovenes([ @companies.first ], "M", 8) + jovenes([ @companies.last ], "H", 14)).call

    assert_empty plan.unplaced
    spill = plan.slots.values.select(&:spill)
    assert spill.any?
    assert spill.all? { |slot| slot.gender == "H" && slot.hallway.name == "A" }
    assert_includes spill.map { |slot| slot.room.number }, "06", "toma los cuartos del final del pasillo"
  end

  test "jovenes in the other gender's hallway sleep at its far end, beside a staff room of their own gender" do
    hallways("A" => "01-06", "B" => "07-09")
    Hallway.find_by!(name: "A").update!(gender: "M")
    Hallway.find_by!(name: "B").update!(gender: "H")
    girls = jovenes([ @companies.first ], "M", 8) + [ counselor("M", company: @companies.first) ]
    boys = jovenes([ @companies.last ], "H", 14) + [ counselor("H", company: @companies.last) ]

    plan = RoomPlanner.new(people: girls + boys).call

    assert_empty plan.unplaced
    row = Room.joins(:hallway).where(hallways: { name: "A" }).order(:position).map { |room| plan.slot_for(room) }
    men = row.each_index.select { |index| row[index]&.gender == "H" }
    assert men.any?, "los hombres toman cuartos del pasillo A"
    assert_equal row.size - 1, men.max, "en la punta del pasillo"
    assert_equal (men.min..men.max).to_a, men, "seguidos"
    assert row[men.min].kind != :jovenes && row[men.min].occupants.none?(&:joven?), "a su lado, hacia adentro, su staff"
    assert men.drop(1).all? { |index| row[index].kind == :jovenes }
  end

  test "the couples get their reserved rooms and coordination sleeps with the auxiliares of their gender" do
    hallways("A" => "01-06", "Z" => "90-93")
    Room.find_by!(number: "90").update!(purpose: :direccion)
    directors = [ adult("director", "H"), adult("director", "M") ]
    coordination = [ adult("coordinador", "M"), adult("auxiliar", "M"), adult("auxiliar", "H"), adult("coordinador", "H") ]
    logistics = [ adult("director_logistica", "H"), adult("director_logistica", "M") ]
    plan = RoomPlanner.new(people: jovenes(@companies, "M", 2) + directors + coordination + logistics).call

    assert_equal "90", plan.assignments[directors.first.id]
    assert_equal plan.assignments[directors.first.id], plan.assignments[directors.last.id]
    assert_equal plan.assignments[logistics.first.id], plan.assignments[logistics.last.id]
    assert_equal plan.assignments[coordination[0].id], plan.assignments[coordination[1].id]
    assert_equal plan.assignments[coordination[2].id], plan.assignments[coordination[3].id]
    assert_not_equal plan.assignments[coordination[0].id], plan.assignments[coordination[2].id]
    assert_empty plan.unplaced
  end

  test "each couple sleeps in the smallest room that fits it, even with a bigger one reserved, which goes to the rest" do
    hallways("A" => "01-03", "Z" => "90-93")
    Room.find_by!(number: "90").update!(purpose: :direccion, capacity: 8)
    Room.find_by!(number: "91").update!(capacity: 2)
    Room.find_by!(number: "92").update!(purpose: :logistica, capacity: 2)
    directors = [ adult("director", "H"), adult("director", "M") ]
    logistics = [ adult("director_logistica", "H"), adult("director_logistica", "M") ]

    plan = RoomPlanner.new(people: jovenes(@companies, "M", 6) + directors + logistics).call

    assert_equal [ "91" ], directors.map { |person| plan.assignments[person.id] }.uniq
    assert_equal [ "92" ], logistics.map { |person| plan.assignments[person.id] }.uniq
    assert_empty plan.unplaced, "24 jóvenes solo caben usando el cuarto de 8"
    assert plan.warnings.any? { |warning| warning.include?("El cuarto 90 está apartado para el matrimonio director") }
  end

  test "when beds run out logistics is left out first, of either gender and even with rooms reserved for it" do
    hallways("A" => "01-05", "B" => "06-10")
    Room.find_by!(number: "05").update!(purpose: :comite_logistica)
    youth = jovenes(@companies, "M", 3) + jovenes(@companies, "H", 5)
    staff = counselors("M", 2) + counselors("H", 2)
    logistics = %w[M M M M H H H H].map { |gender| build("logistica#{gender}", "logistica", gender) }

    plan = RoomPlanner.new(seed: 6, people: youth + staff + logistics).call

    assert_equal [ "logistica" ], plan.unplaced.map { |person, _| person.rol }.uniq
    assert plan.slots.values.none? { |slot| slot.occupants.any?(&:joven?) && !slot.occupants.all?(&:joven?) }
    assert plan.warnings.any? { |warning| warning.match?(/Faltan? \d+ camas? para logística/) }
  end

  test "with the staff kept in their rooms, it says that logistics holds beds the jovenes need" do
    hallways("A" => "01-03")
    logistics = adult("logistica", "M").tap { |person| person.update!(room: "01") }

    plan = RoomPlanner.new(keep_staff: true, people: jovenes(@companies, "M", 3) + [ logistics ]).call

    assert_equal "01", plan.assignments[logistics.id]
    assert_equal 4, plan.unplaced.size
    assert plan.warnings.any? { |warning| warning.include?("«Reordenar al staff»") }
  end

  test "the small rooms go to staff by priority, in pairs of one gender, and never to jovenes while there are other beds" do
    hallways("A" => "01-08", "B" => "09-16", "S" => "20-23")
    Room.where(number: %w[20 21 22 23]).update_all(capacity: 2)
    couple = [ adult("director", "H"), adult("director", "M") ]
    staff = %w[coordinador auxiliar logistica].flat_map { |rol| %w[M H].map { |gender| build("#{rol}#{gender}", rol, gender) } }
    staff += [ build("logistica2M", "logistica", "M"), build("logistica2H", "logistica", "H") ]
    people = jovenes(@companies, "M", 5) + jovenes(@companies, "H", 5) + counselors("M", 2) + counselors("H", 2) + couple + staff

    plan = RoomPlanner.new(seed: 3, people: people).call

    small = plan.slots.values.select { |slot| slot.room.capacity == 2 }
    assert_empty plan.unplaced
    assert_equal [ %w[auxiliar coordinador], %w[auxiliar coordinador], %w[director director], %w[logistica logistica] ],
                 small.map { |slot| slot.occupants.map(&:rol).sort }.sort
    assert small.reject { |slot| slot.kind == :direccion }.all? { |slot| slot.occupants.map(&:gender).uniq.one? }
  end

  test "a small room set aside or out of use is not handed out" do
    hallways("A" => "01-04", "S" => "20-21")
    Room.find_by!(number: "20").update!(capacity: 2, purpose: :fuera_de_uso)
    Room.find_by!(number: "21").update!(capacity: 2, purpose: :direccion)
    staff = [ build("coordinadorM", "coordinador", "M"), build("auxiliarM", "auxiliar", "M") ]

    plan = RoomPlanner.new(people: jovenes(@companies, "M", 2) + staff).call

    assert_empty plan.unplaced
    assert plan.assignments.values.none? { |number| %w[20 21].include?(number) }
  end

  test "a joven without a bed takes the one of logistics even when it shares a room with counselors of the other gender" do
    hallways("A" => "01-02", "B" => "03-05")
    Hallway.find_by!(name: "A").update!(gender: "M")
    Hallway.find_by!(name: "B").update!(gender: "H")
    women = counselors("M", 4) + Array.new(4) { build("logisticaM", "logistica", "M") }

    plan = RoomPlanner.new(people: jovenes(@companies, "H", 4) + women).call

    assert_equal 4, plan.unplaced.size
    assert_equal [ "logistica" ], plan.unplaced.map { |person, _| person.rol }.uniq
    assert plan.slots.values.all? { |slot| slot.occupants.size <= slot.room.capacity && slot.occupants.map(&:gender).uniq.one? }
  end

  test "rooms out of use are never taken" do
    hallways("A" => "01-04")
    Room.find_by!(number: "02").update!(purpose: :fuera_de_uso)
    plan = RoomPlanner.new(people: jovenes([ @companies.first ], "M", 8)).call

    assert_not plan.assignments.value?("02")
  end

  test "applying writes each room on the fichas and clears whoever was left out" do
    hallways("A" => "01-04")
    girls = jovenes([ @companies.first ], "M", 3).each(&:save!)
    stranger = Participant.create!(first_name: "Fuera", last_name: "Plan", age: 15, shirt_number: "m", gender: "M", rol: "joven",
                                   stake: "bello_horizonte", ward: "la_rotonda", room: "99")
    logistics = adult("logistica", "H").tap { |person| person.update!(room: "L1") }

    plan = RoomPlanner.new(people: girls).call
    plan.apply!

    assert girls.all? { |girl| girl.reload.room.present? }
    assert_nil stranger.reload.room, "fuera de la propuesta queda sin cuarto"
    assert_nil logistics.reload.room, "un cuarto escrito a mano no sobrevive"
  end

  test "everybody gets a room; logistics fills the spare beds of the adults of its gender, never with jovenes" do
    hallways("A" => "01-08", "B" => "09-16")
    Participant.where.not(room: nil).update_all(room: "L1")
    committee = [ adult("logistica", "M"), adult("logistica", "M"), adult("logistica", "H") ]
    jovenes(@companies, "M", 3).each(&:save!)
    jovenes(@companies, "H", 3).each(&:save!)

    plan = RoomPlanner.new(seed: 2).call
    plan.apply!

    assert_empty plan.unplaced
    assert_equal 0, Participant.where(room: [ nil, "", "L1" ]).count, "todo el mundo tiene un cuarto del hotel"
    rooms = committee.map { |person| plan.slots.values.find { |slot| slot.occupants.include?(person) } }
    assert_equal rooms[0], rooms[1]
    assert_equal [ participants(:maria), *committee.first(2) ].to_set, rooms[0].occupants.to_set, "con la consejera, que tenía camas libres"
    assert_equal :comite_logistica, rooms[2].kind, "sin consejeros con camas libres, cuarto propio"
    assert rooms.all? { |slot| slot.occupants.none?(&:joven?) && slot.occupants.map(&:gender).uniq.one? }
  end

  test "with the hotel tight, jovenes fill their rooms (mixing companies) and the adults of a gender share theirs" do
    hallways("A" => "01-05")
    girls = jovenes(@companies, "M", 3)
    staff = counselors("M", 2) + %w[coordinador auxiliar consejero_asistente logistica logistica].map { |rol| build("#{rol}M", rol, "M") }

    plan = RoomPlanner.new(seed: 4, people: girls + staff).call

    assert_empty plan.unplaced, "12 jóvenes y 7 adultos caben justo en 5 cuartos de 4"
    assert_equal 3, plan.jovenes_slots.size, "los cuartos de jóvenes se llenan para dejar libres los del staff"
    adult_slots = plan.slots.values.reject { |slot| slot.kind == :jovenes }
    assert_equal 2, adult_slots.size
    assert adult_slots.all? { |slot| slot.occupants.none?(&:joven?) && slot.occupants.map(&:gender).uniq == [ "M" ] }
    assert adult_slots.any? { |slot| slot.kind == :staff }, "consejeras, coordinación y logística comparten cuarto"
  end

  test "when beds run out the couples and the jovenes go first, and the staff left out is announced" do
    hallways("A" => "01-04")
    directors = [ build("DirectorH", "director", "H"), build("DirectorM", "director", "M") ]
    girls = jovenes([ @companies.first ], "M", 8)
    staff = counselors("M", 2) + Array.new(4) { |index| build("Auxiliar#{index}", "auxiliar", "M") }

    plan = RoomPlanner.new(people: directors + girls + staff).call

    assert_equal plan.assignments[directors.first.id], plan.assignments[directors.last.id]
    assert girls.all? { |girl| plan.assignments.key?(girl.id) }, "ningún joven se queda sin cuarto por el staff"
    assert_equal 2, plan.unplaced.size
    assert plan.unplaced.none? { |person, _| person.joven? }
    assert_includes plan.warnings, "Faltan 2 camas para el staff (mujeres): agrega cuartos o camas en la configuración del hotel."
  end

  test "the hallway form understands ranges and keeps the zeros" do
    assert_equal %w[017 018 019 040], Hallway.parse_numbers("017-019, 040")
    hallway = Hallway.create!(name: "X", new_rooms: "7-9", new_rooms_capacity: 5)
    assert_equal [ [ "7", 5 ], [ "8", 5 ], [ "9", 5 ] ], hallway.rooms.map { |room| [ room.number, room.capacity ] }
    assert_not Hallway.new(name: "Y", new_rooms: "8").valid?, "el cuarto 8 ya existe"
  end

  test "renaming a room moves its occupants" do
    hallways("A" => "01")
    joven = participants(:juan).tap { |person| person.update!(room: "01") }
    Room.find_by!(number: "01").update!(number: "101")
    assert_equal "101", joven.reload.room
  end

  test "with the staff kept in their rooms only the jovenes move, never into a staff room, near their counselors" do
    hallways("A" => "01-06", "B" => "07-12")
    first, last = @companies.first, @companies.last
    counselor_last = counselor("M", company: last).tap { |person| person.room = "01" }
    counselor_first = counselor("M", company: first).tap { |person| person.room = "07" }
    coordinator = build("Coordinadora", "coordinador", "M", room: "06")
    elsewhere = build("Logistica", "logistica", "M", room: "Casa")
    youth = jovenes([ first ], "M", 8) + jovenes([ last ], "M", 8)

    plan = RoomPlanner.new(seed: 5, keep_staff: true, people: youth + [ counselor_last, counselor_first, coordinator, elsewhere ]).call

    assignments = plan.assignments
    assert_equal "01", assignments[counselor_last.id]
    assert_equal "07", assignments[counselor_first.id]
    assert_equal "06", assignments[coordinator.id]
    assert_nil assignments[elsewhere.id]
    assert_includes plan.kept_ids, elsewhere.id
    assert_empty plan.unplaced
    plan.jovenes_slots.each { |slot| assert_not_includes %w[01 06 07], slot.room.number }
    hall_of = ->(company) { plan.jovenes_slots.select { |slot| slot.occupants.any? { |person| person.company_id == company.id } }.map { |slot| slot.hallway.name }.uniq }
    assert_equal [ "A" ], hall_of.(last)
    assert_equal [ "B" ], hall_of.(first)
  end

  test "applying with the staff kept leaves every staff room as it was, hand-written ones included" do
    hallways("A" => "01-04")
    staff = adult("consejero", "M").tap { |person| person.update!(room: "01") }
    outside = adult("logistica", "M").tap { |person| person.update!(room: "Casa") }
    youth = Array.new(3) { |index| adult("joven", "M").tap { |person| person.update!(first_name: "J#{index}", age: 15) } }

    plan = RoomPlanner.new(keep_staff: true, people: youth + [ staff, outside ]).call
    plan.apply!

    assert_equal "01", staff.reload.room
    assert_equal "Casa", outside.reload.room
    assert youth.map { |person| person.reload.room }.all? { |room| %w[02 03 04].include?(room) }
  end

  private
    def hallways(layout)
      layout.each_with_index do |(name, numbers), index|
        Hallway.create!(name: name, position: index + 1, new_rooms: numbers, new_rooms_capacity: 4)
      end
    end

    def jovenes(companies, gender, per_company)
      companies.flat_map do |company|
        Array.new(per_company) { |index| build("Joven#{company.number}#{gender}#{index}", "joven", gender, company: company) }
      end
    end

    def counselors(gender, count)
      Array.new(count) { |index| counselor(gender, company: @companies[index % @companies.size]) }
    end

    def counselor(gender, company:)
      build("Consejero#{gender}#{company.number}", "consejero", gender, company_id: company.id)
    end

    def adult(rol, gender)
      Participant.create!(first_name: "#{rol}#{gender}", last_name: "Prueba", age: 40, stake: "bello_horizonte",
                          ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol)
    end

    def build(name, rol, gender, **attrs)
      Participant.new(id: SecureRandom.uuid, first_name: name, last_name: "Prueba", age: rol == "joven" ? 15 : 30,
                      stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, **attrs)
    end
end
