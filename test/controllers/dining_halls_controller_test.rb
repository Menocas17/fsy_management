require "test_helper"

class DiningHallsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @lunch = Activity.create!(title: "Almuerzo", category: :comida, date: Rails.configuration.x.event_start_on.to_s,
                              start_time: "12:00", end_time: "13:00", location: "Comedor")
    @companies = (901..904).to_h { |number| [ number, Company.create!(name: "C", number: number) ] }
    sign_in_as(users(:one))
  end

  test "the companies are split by ranges and each viewer gets their own hall" do
    split "901 a 902", "903-904"
    assert_redirected_to dining_halls_path
    assert_equal %w[salon_nicaragua salon_nicaragua salon_las_americas salon_las_americas], halls
    assert_match "Salón Nicaragua, compañías 901 a 902", AuditLog.companias.recent.first.summary

    get agenda_activity_path(@lunch)
    assert_select "p", text: "Salón Nicaragua · compañías 901 a 902"
    assert_select "p", text: "Salón Las Américas · compañías 903 a 904"

    AgendaPlaces.locate("salon-las-americas", x: 420, y: 700)
    AppSetting[CompanyReveal::JOVENES_KEY] = "1"
    sign_in_joven(@companies[903])
    get agenda_activity_path(@lunch)
    assert_select "p", text: "Salón Las Américas · el de tu compañía"
    assert_select "p", text: /Salón Nicaragua/, count: 0
    assert_select "a[data-activity-map]", 1
    get agenda_activity_map_path(@lunch)
    assert_select "[data-hotel-map-target=pin][data-x='420.0']"
  end

  test "a joven whose company isn't open yet doesn't learn which hall is theirs" do
    split "901 a 902", "903 a 904"
    sign_in_joven(@companies[903])
    get agenda_activity_path(@lunch)
    assert_select "p", text: "Salón Nicaragua"
    assert_select "p", text: "Salón Las Américas"
    assert_select "p", text: /tu compañía|compañías 90/, count: 0
    get dining_halls_path
    assert_redirected_to dashboard_path
  end

  test "a company in both halls or a text that isn't a range saves nothing" do
    split "901 a 903", "903 a 904"
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /dos salones: 903/
    split "904 a 901", "hola"
    assert_select "[role=alert] p", 2
    assert_select "input[value='904 a 901']"
    assert_equal [ nil ] * 4, halls
  end

  test "whoever is left out has no hall, and saving the same adds nothing to Historial" do
    split "901, 903", "904"
    get dining_halls_path
    assert_select "[data-without-hall]", text: /902/
    assert_select "input[value='901, 903']"
    assert_no_difference(-> { AuditLog.count }) { split "901, 903", "904" }
  end

  test "a hall with the name of a hotel salon already has its pin, and the place opens the split" do
    assert_equal "S4", AgendaPlaces.for("Salón Nicaragua").code
    get agenda_place_path("comedor")
    assert_redirected_to dining_halls_path
    get agenda_place_path("salon-las-americas")
    assert_response :success
  end

  private
    def split(nicaragua, americas)
      patch dining_halls_path, params: { salones: { salon_nicaragua: nicaragua, salon_las_americas: americas } }
    end

    def halls
      @companies.values.map { |company| company.reload.dining_hall }
    end

    def sign_in_joven(company)
      participants(:juan).update_columns(company_id: company.id)
      sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))
    end
end
