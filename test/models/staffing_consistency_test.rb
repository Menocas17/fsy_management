require "test_helper"

# Las plazas del staff cuando una ficha cambia de rol o de género: nadie queda ocupando un lugar que ya no se ve,
# y un cambio que no cabe se explica en vez de responder con un error 500.
class StaffingConsistencyTest < ActiveSupport::TestCase
  setup do
    @branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @man = staff("Byron", "H", "auxiliar")
    @woman = staff("Esther", "M", "auxiliar")
    Membership.create!(associable: @branch, participant: @man)
    Membership.create!(associable: @branch, participant: @woman)
  end

  test "an auxiliar who changes role frees their place in the auxiliar company" do
    @man.update!(rol: :logistica)

    assert_empty @man.memberships.reload
    replacement = staff("Marvin", "H", "auxiliar")
    assert Membership.new(associable: @branch, participant: replacement).save
  end

  test "an auxiliar can't switch to a gender whose place is taken, and it says why" do
    assert_not @man.update(gender: "M")
    assert_match(/ya tiene coordinador auxiliar mujer: Esther/, @man.errors.full_messages.to_sentence)

    @woman.memberships.destroy_all
    assert @man.update(gender: "M")
    assert_equal Participant.genders["M"], @man.memberships.sole.gender
  end

  test "a counselor who becomes other staff leaves their company; one who becomes a joven keeps it" do
    company = Company.create!(number: 4)
    counselor = staff("Diana", "M", "consejero")
    counselor.update!(company: company)
    assert_equal 1, counselor.memberships.count

    counselor.update!(rol: :logistica)
    assert_nil counselor.reload.company_id
    assert_empty counselor.memberships

    other = staff("Elías", "H", "consejero")
    other.update!(company: company)
    other.update!(rol: :joven)
    assert_equal company.id, other.reload.company_id
    assert_empty other.memberships
  end

  test "stake names keep their accents" do
    assert_equal "Las Américas", Participant.new(stake: "las_americas").stake_name
    assert_equal "Puerto Cabezas", Participant.stake_short_name("puerto_cabezas")
    assert_includes Participant.stake_options, [ "Las Américas", "las_americas" ]
  end

  private
    def staff(first_name, gender, rol)
      Participant.create!(first_name: first_name, last_name: "Prueba", age: 30, gender: gender, rol: rol,
                          stake: "villa_flor", shirt_number: "m")
    end
end
