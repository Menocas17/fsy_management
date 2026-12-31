require "test_helper"

class SpecialNeedsTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 3)
    @counselor = person("Carlos", "consejero")
    @company.memberships.create!(participant: @counselor)
    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    sign_in_as account(@counselor)
  end

  test "emotional and health needs come first, those with only a diet after" do
    diet = joven("Abel", diet: "Sin gluten")
    both = joven("Beto", diet: "Vegetariana", emotional_information: "Tiene ansiedad")
    health = joven("Caro", medical_information: "Asma leve")
    joven("Dora", medical_information: "Ninguna", diet: "Como de todo", emotional_information: "Me siento bien")
    get dashboard_path

    assert_select "details[data-special-needs]:not([open])", text: /3 jóvenes de tu compañía/
    assert_equal [ both, health, diet ].map { |person| person.id.to_s }, css_select("[data-special-need]").pluck("data-special-need")
    assert_select "[data-special-need='#{both.id}'] [data-chip]", 2
    assert_select "[data-special-needs-group='solo-alimentacion'] [data-special-need='#{diet.id}']"
    refute_includes response.body, "ansiedad", "el inicio no cuenta el detalle"
  end

  test "an allergy written in the diet counts as health" do
    assert_equal %i[salud dieta], joven("Abel", diet: "Alergia al maní").care_needs
  end

  test "only the counselor's own jóvenes who are coming" do
    joven("Abel", diet: "Sin gluten", company: Company.create!(number: 4))
    joven("Beto", diet: "Sin gluten", event_attendance: :no_asistira)
    get dashboard_path

    assert_select "[data-special-needs]", 0
  end

  test "nothing shows while the jóvenes are closed" do
    joven("Abel", emotional_information: "Tiene ansiedad")
    CompanyReveal.close_jovenes!
    get dashboard_path

    assert_response :success
    assert_select "[data-special-needs]", 0
  end

  test "nobody else gets the card" do
    joven("Abel", emotional_information: "Tiene ansiedad")
    %w[logistica director auxiliar].each do |rol|
      sign_in_as account(person("Otro #{rol}", rol))
      get dashboard_path

      assert_select "[data-special-needs]", 0
    end
  end

  private
    def person(name, rol, **attributes)
      Participant.new(first_name: name, last_name: "Prueba", gender: "H", rol: rol, **attributes).tap { |record| record.save!(validate: false) }
    end

    def joven(name, **attributes)
      person(name, "joven", company: @company, **attributes)
    end

    def account(participant)
      User.create!(email_address: "#{participant.id}@fsy.com", password: "Prueba1234!", participant: participant)
    end
end
