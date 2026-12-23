require "test_helper"

class StaffPlacementSuggesterTest < ActiveSupport::TestCase
  def person(rol, gender, ward: "la_rotonda", company: nil)
    Participant.create!(first_name: "P#{SecureRandom.hex(2)}", last_name: rol.to_s, age: rol == :joven ? 15 : 30, stake: "bello_horizonte",
                        ward: ward, shirt_number: "m", gender: gender, rol: rol, company: company)
  end

  test "a counselor is offered only companies missing one of their gender, away from their ward" do
    full = Company.create!(number: 1)
    ward_heavy = Company.create!(number: 2)
    clean = Company.create!(number: 3)
    person(:consejero, "H", company: full)
    2.times { person(:joven, "H", company: ward_heavy) }
    person(:joven, "M", ward: "ducuali", company: clean)

    numbers = StaffPlacementSuggester.new(rol: "consejero", gender: "H", ward: "la_rotonda").call.map { |s| s.company.number }
    assert_equal [ 3, 2 ], numbers
  end

  test "a partner from the same ward weighs against the company" do
    with_partner = Company.create!(number: 1)
    Company.create!(number: 2)
    person(:consejero, "M", company: with_partner)

    suggestions = StaffPlacementSuggester.new(rol: "consejero", gender: "H", ward: "la_rotonda").call
    assert_equal 2, suggestions.first.company.number
    assert suggestions.last.reasons.any? { |reason| reason.text.include?("mismo barrio") }
  end

  test "coordinadores auxiliares go to auxiliar companies with their slot free" do
    taken = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    free = AuxiliarCompany.create!(name: "Auxiliar Beta")
    taken.memberships.create!(participant: person(:auxiliar, "M"))

    assert_equal [ free ], StaffPlacementSuggester.new(rol: "auxiliar", gender: "M").call.map(&:company)
    assert_equal 2, StaffPlacementSuggester.new(rol: "auxiliar", gender: "H").call.size
    assert_empty StaffPlacementSuggester.new(rol: "logistica", gender: "H").call
  end

  test "creating an auxiliar with an auxiliar company places them in it" do
    branch = AuxiliarCompany.create!(name: "Auxiliar Gamma")
    auxiliar = Participant.create!(first_name: "Ana", last_name: "Aux", age: 30, stake: "bello_horizonte", shirt_number: "m",
                                   gender: "M", rol: :auxiliar, auxiliar_company_id: branch.id)
    assert_equal [ auxiliar ], branch.auxiliars.to_a
  end
end
