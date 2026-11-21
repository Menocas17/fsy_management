require "test_helper"

class AuxiliarCompanyTest < ActiveSupport::TestCase
  setup do
    @first = create_coordinator("Marta", "M")
    @second = create_coordinator("Iván", "H")
    @auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar Alfa")
  end

  test "both coordinators look after every auxiliary company, him first" do
    other = AuxiliarCompany.create!(name: "Auxiliar Beta")

    [ @auxiliar_company, other ].each do |auxiliar_company|
      assert_equal [ @second, @first ], auxiliar_company.coordinators
      assert_equal "Iván Prueba y Marta Prueba", auxiliar_company.coordinator_name
    end
    assert_equal [ @auxiliar_company, other ].sort_by(&:id), AuxiliarCompany.for_coordinator(@first).sort_by(&:id)
    assert_equal [ @auxiliar_company, other ].sort_by(&:id), AuxiliarCompany.for_coordinator(@second).sort_by(&:id)
    assert_empty AuxiliarCompany.coordinated_by(participants(:maria))
  end

  test "sees the counselors and jóvenes of its companies" do
    company = Company.create!(number: 1, auxiliar_company: @auxiliar_company)
    company.memberships.create!(participant: participants(:maria))
    participants(:juan).update!(company: company)

    assert_equal [ participants(:maria) ], @auxiliar_company.counselors.to_a
    assert_equal [ participants(:juan) ], @auxiliar_company.jovenes.to_a
  end

  test "an auxiliar's scope covers the companies of their auxiliary company" do
    company = Company.create!(number: 1, auxiliar_company: @auxiliar_company)
    company.memberships.create!(participant: participants(:maria))
    auxiliar = Participant.create!(first_name: "Luis", last_name: "Prueba", age: 30, stake: "bello_horizonte",
                                   shirt_number: "m", gender: "H", rol: "auxiliar")
    @auxiliar_company.memberships.create!(participant: auxiliar)

    assert_equal [ company ], auxiliar.auxiliar_scope[:companies]
    assert_equal [ participants(:maria) ], auxiliar.auxiliar_scope[:counselors]
  end

  test "labels its company numbers as a range and its badge initial" do
    [ 3, 1, 2 ].each { |number| Company.create!(number: number, auxiliar_company: @auxiliar_company) }

    assert_equal "1–3", @auxiliar_company.reload.company_numbers_label
    assert_equal "A", @auxiliar_company.initial
  end

  test "names the gap when nobody coordinates it" do
    Participant.coordinador.destroy_all
    assert_equal "Sin coordinador", AuxiliarCompany.new(name: "Auxiliar Beta").coordinator_name
  end

  test "is complete only with both auxiliares, both assistant counselors and both counselors in every company" do
    assert_equal :no_auxiliars, @auxiliar_company.staff_status

    @auxiliar_company.memberships.create!(participant: create_staff("Luis", "auxiliar", "H"))
    assert_equal :missing_auxiliar, @auxiliar_company.reload.staff_status

    @auxiliar_company.memberships.create!(participant: create_staff("Ana", "auxiliar", "M"))
    assert_equal :missing_assistant, @auxiliar_company.reload.staff_status

    @auxiliar_company.memberships.create!(participant: create_staff("Pedro", "consejero_asistente", "H"))
    @auxiliar_company.memberships.create!(participant: create_staff("Sara", "consejero_asistente", "M"))
    assert_equal :no_companies, @auxiliar_company.reload.staff_status

    first = Company.create!(number: 1, auxiliar_company: @auxiliar_company)
    second = Company.create!(number: 2, auxiliar_company: @auxiliar_company)
    [ first, second ].each do |company|
      company.memberships.create!(participant: create_staff("Hugo#{company.number}", "consejero", "H"))
    end
    first.memberships.create!(participant: create_staff("Eva1", "consejero", "M"))
    assert_equal :missing_counselors, @auxiliar_company.reload.staff_status
    assert_not @auxiliar_company.staff_complete?

    second.memberships.create!(participant: create_staff("Eva2", "consejero", "M"))
    assert_equal :complete, @auxiliar_company.reload.staff_status
    assert @auxiliar_company.staff_complete?
  end

  private
    def create_staff(first_name, rol, gender)
      Participant.create!(first_name: first_name, last_name: "Prueba", age: 30, stake: "bello_horizonte",
                          shirt_number: "m", gender: gender, rol: rol)
    end

    def create_coordinator(first_name, gender)
      Participant.create!(first_name: first_name, last_name: "Prueba", age: 40, stake: "bello_horizonte",
                          shirt_number: "m", gender: gender, rol: "coordinador")
    end
end
