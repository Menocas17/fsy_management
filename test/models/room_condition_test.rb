require "test_helper"

class RoomConditionTest < ActiveSupport::TestCase
  test "each kind reads as a sentence" do
    place = RoomCondition.new(kind: :lugar, strength: :preferencia, who: [ RoomCondition::JOVENES_LINE, { "field" => "condicion", "op" => "es_uno_de", "values" => %w[Asma Epilepsia] } ],
                              place: [ { "field" => "distancia_staff", "op" => "hasta", "value" => "2" } ])
    assert_equal "Jóvenes con asma o epilepsia deberían quedar a 2 cuartos o menos del staff", place.sentence

    group = RoomCondition.new(kind: :grupo, who: [ RoomCondition::JOVENES_LINE ], settings: { "field" => "barrio", "max" => "2" })
    assert_equal "En un cuarto no debe haber más de 2 jóvenes del mismo barrio", group.sentence

    roles = RoomCondition.new(kind: :roles, strength: :preferencia, who: [ { "field" => "rol", "op" => "es_uno_de", "values" => [ "logistica" ] } ],
                              settings: { "roles" => %w[consejero consejero_asistente], "scope" => "pasillo" })
    assert_equal "Personas con rol Logística no deberían compartir pasillo con Consejero ni Consejero asistente", roles.sentence
  end

  test "lines are cleaned, and an impossible or empty one is refused" do
    rule = RoomCondition.new(kind: :lugar, who: { "0" => { "field" => "edad", "op" => "raro", "value" => " 15 " }, "1" => { "field" => "nada" } },
                             place: [ { "field" => "pasillo", "op" => "es_uno_de", "values" => [ "" ] } ])
    assert_not rule.valid?
    assert_equal [ { "field" => "edad", "op" => "igual", "value" => "15" } ], rule.who
    assert_includes rule.errors[:base], "En «Dónde», «Pasillo» lleva al menos una opción"

    range = RoomCondition.new(kind: :grupo, who: [ { "field" => "edad", "op" => "entre", "value" => "17", "value2" => "14" } ], settings: { "field" => "edad", "max" => "1" })
    assert_not range.valid?
    assert_includes range.errors[:base], "En «Quiénes», «Edad» tiene un rango imposible (17 a 14)"
  end

  test "numbers are never reused" do
    first = RoomCondition.create!(kind: :roles, settings: { "roles" => [ "logistica" ] })
    first.destroy!
    assert_equal first.number + 1, RoomCondition.create!(kind: :roles, settings: { "roles" => [ "logistica" ] }).number
  end
end
