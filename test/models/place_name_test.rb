require "test_helper"

class PlaceNameTest < ActiveSupport::TestCase
  test "stakes lose the official city, the English word and «Estaca»" do
    assert_equal "Universitaria", PlaceName.stake("Managua Nicaragua Universitaria Stake")
    assert_equal "Universitaria", PlaceName.stake("Estaca universitaria ")
    assert_equal "Jinotepe", PlaceName.stake("jinotepe")
    assert_equal "Las Palmas", PlaceName.stake("Las Palmas District")
    assert_equal "León", PlaceName.stake("León Nicaragua Stake")
    assert_nil PlaceName.stake("N/A")
  end

  test "wards and branches come out in Spanish, and placeholders empty" do
    assert_equal "Barrio San Judas", PlaceName.ward("San Judas Ward")
    assert_equal "Barrio San Judas", PlaceName.ward("barrio san judas")
    assert_equal "Rama Tipitapa", PlaceName.ward("Tipitapa Branch")
    assert_equal "El Rosario", PlaceName.ward("El Rosario ")
    assert_equal "Barrio La Máximo Jerez", PlaceName.ward("La máximo jerez ward")
    [ "nil", "NA", "n/a", "-", "Ninguno", "Ward" ].each { |value| assert_nil PlaceName.ward(value), value }
  end

  test "bishops lose the title and get capitals; emails are lowercased" do
    assert_equal "Guillermo Torres", PlaceName.bishop_name("Obispo guillermo torres")
    assert_equal "Leonel Cruz", PlaceName.bishop_name("Pdte. Leonel cruz")
    assert_equal "Juan de la Cruz", PlaceName.bishop_name("presidente de rama juan de la cruz")
    assert_nil PlaceName.bishop_name("NA")
    assert_equal "carlos@gmail.com", PlaceName.email(" Carlos@Gmail.com ")
    assert_nil PlaceName.email("N/A")
  end

  test "a ficha saves them clean, and an untouched one isn't rewritten" do
    staff = Participant.create!(first_name: "Ana", last_name: "Staff", age: 30, gender: "M", rol: "logistica", shirt_number: "m",
                                stake: Participant::OTHER_STAKE, other_stake: "Managua Nicaragua Universitaria Stake",
                                other_ward: "San Judas Ward", bishop_name: "obispo guillermo torres", bishop_email: "NA")
    assert_equal [ "Universitaria", "Barrio San Judas", "Guillermo Torres", nil ],
                 [ staff.other_stake, staff.other_ward, staff.bishop_name, staff.bishop_email ]

    staff.update_columns(other_ward: "Ward X")
    staff.reload.update!(phone_number: "88887777")
    assert_equal "Ward X", staff.reload.other_ward
  end

  test "the cleanup task's service unifies bishops and fills the missing email" do
    Participant.update_all(contact_info: {})
    one = Participant.create!(first_name: "Uno", last_name: "C", age: 25, stake: "villa_flor", shirt_number: "m", gender: "H",
                              rol: :consejero, bishop_name: "Guillermo Torres")
    two = Participant.create!(first_name: "Dos", last_name: "C", age: 25, stake: "villa_flor", shirt_number: "m", gender: "H",
                              rol: :consejero, bishop_name: "Guillermo José Torres", bishop_email: "gt@iglesia.org")
    staff = Participant.create!(first_name: "Tres", last_name: "S", age: 30, gender: "M", rol: "logistica", shirt_number: "m",
                                stake: Participant::OTHER_STAKE, other_stake: "Jinotepe")
    staff.update_columns(other_ward: "nil", other_stake: "Jinotepe Stake")

    cleanup = PlaceNameCleanup.new
    assert_equal [ [ "Guillermo José Torres", [ "Guillermo Torres", "Guillermo José Torres" ] ] ], cleanup.merged_bishops
    assert_equal 2, cleanup.run

    assert_equal [ "Guillermo José Torres", "gt@iglesia.org" ], [ one.reload.bishop_name, one.bishop_email ]
    assert_equal "Guillermo José Torres", two.reload.bishop_name
    assert_equal [ "Jinotepe", nil ], [ staff.reload.other_stake, staff.other_ward ]
    assert AuditLog.exists?(category: "participantes", action: "updated")
    assert_empty PlaceNameCleanup.new.changes
  end
end
