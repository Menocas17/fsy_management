require "test_helper"

class HeadcountsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @day = Rails.configuration.x.event_start_on
    @lunch = Activity.create!(title: "Almuerzo", category: :comida, date: @day.to_s, start_time: "12:00", end_time: "13:00", headcount: true)
    @branch = AuxiliarCompany.create!(name: "Auxiliar Prueba")
    @company = Company.create!(name: "Compañía 990", number: 990, auxiliar_company: @branch)
    @other = Company.create!(name: "Compañía 991", number: 991)
    @carla = person("Carla", "consejero", "M", company_id: @company.id)
    @ana = person("Ana", "auxiliar", "M")
    @branch.memberships.create!(participant: @ana, role: :auxiliar, gender: @ana.gender)
    @juan = person("Juan", "joven", "H", company_id: @company.id)
    @luz = person("Luz", "joven", "M", company_id: @company.id)
    @fer = person("Fer", "joven", "M", company_id: @other.id)
    travel_to @lunch.starts_at + 5.minutes
  end

  test "someone missing alerts the branch once, and complete clears it" do
    sign_in_as account(@carla)
    assert_difference -> { Alert.count }, 1 do
      send_count missing: [ @juan.id, @fer.id ]
      send_count missing: [ @juan.id ]
    end
    assert_redirected_to headcount_company_path(@lunch, @company)
    assert_equal [ @juan.id ], Headcount.sole.missing_ids, "solo cuentan los jóvenes de la compañía"
    alert = Alert.recent.first
    assert_equal [ @ana.id ], alert.recipient_ids
    assert_equal "Falta 1 joven de Compañía 990", alert.title

    assert_no_difference(-> { Alert.count }) { send_count completa: 1 }
    get agenda_activity_path(@lunch)
    assert_select "[data-headcount-status=completa]"
  end

  test "from the activity's sheet the same frame comes back" do
    sign_in_as account(@carla)
    frame = "details_activity_#{@lunch.id}"
    post headcount_company_path(@lunch, @company), params: { completa: 1 }, headers: { "Turbo-Frame" => frame }
    assert_redirected_to agenda_activity_path(@lunch)
    follow_redirect!
    assert_select "turbo-frame##{frame} [data-headcount-status=completa]"
  end

  test "the auxiliar sees only their branch, and may take it" do
    sign_in_as account(@ana)
    get headcount_path(@lunch)
    assert_select "[data-headcount-company]", 1
    assert_select "[data-headcount-company='990'][data-status=sin_reportar]"
    send_count missing: [ @luz.id ]
    get headcount_path(@lunch)
    assert_select "[data-figure=faltan]", text: "1"
    send_count company: @other, completa: 1
    assert_redirected_to agenda_path
    assert_equal 1, Headcount.count
  end

  test "a counselor doesn't open the panel nor another company, and a joven nothing" do
    sign_in_as account(@carla)
    get headcount_path(@lunch)
    assert_redirected_to agenda_path
    get headcount_company_path(@lunch, @other)
    assert_redirected_to agenda_path

    sign_in_as account(@juan)
    get agenda_activity_path(@lunch)
    assert_select "[data-headcount]", false
    assert_no_difference(-> { Headcount.count }) { send_count completa: 1 }
  end

  test "it opens half an hour before and closes an hour after" do
    sign_in_as account(@carla)
    [ @lunch.starts_at - 31.minutes, @lunch.ends_at + 61.minutes ].each do |time|
      travel_to time
      assert_no_difference(-> { Headcount.count }) { send_count completa: 1 }
    end
    travel_to @lunch.starts_at - 29.minutes
    assert_difference(-> { Headcount.count }, 1) { send_count completa: 1 }
  end

  test "what is tried before the FSY alerts nobody and doesn't count that day" do
    travel_to Activity.event_days.first.beginning_of_day - 3.days
    sign_in_as account(@carla)
    assert_no_difference(-> { Alert.count }) { send_count missing: [ @juan.id ] }
    get agenda_activity_path(@lunch)
    assert_select "[data-headcount-status=faltan]"

    travel_to @lunch.starts_at
    sign_in_as account(@carla)
    get agenda_activity_path(@lunch)
    assert_response :success
    assert_select "[data-headcount-status]", false
    assert_difference(-> { Alert.count }, 1) { send_count missing: [ @juan.id ] }
  end

  test "sending without marking anyone, or with the jóvenes closed, saves nothing" do
    sign_in_as account(@carla)
    send_count
    assert_equal "Marca a quién falta.", flash[:alert]
    CompanyReveal.close_jovenes!
    send_count completa: 1
    get agenda_activity_path(@lunch)
    assert_select "[data-headcount]", false
    assert_equal 0, Headcount.count
  end

  test "coordination asks for a headcount without an alert" do
    sign_in_as users(:one)
    assert_no_difference(-> { Alert.count }) { patch activity_path(@lunch), params: { activity: { title: "Almuerzo", headcount: "0" } } }
    assert_not @lunch.reload.headcount?
    get headcount_path(@lunch)
    assert_response :not_found
  end

  test "turned off, nobody sees it nor sends it, and what each activity asked for stays" do
    Rails.configuration.x.headcounts = false
    sign_in_as account(@carla)
    get agenda_activity_path(@lunch)
    assert_select "[data-headcount]", false
    assert_no_difference(-> { Headcount.count }) { send_count completa: 1 }
    assert_redirected_to agenda_path
    assert_equal "El recuento está desactivado.", flash[:alert]

    sign_in_as users(:one)
    get edit_activity_path(@lunch)
    assert_select "input[name='activity[headcount]']", false
    patch activity_path(@lunch), params: { activity: { title: "Almuerzo" } }
    assert @lunch.reload.headcount?
  ensure
    Rails.configuration.x.headcounts = true
  end

  private
    def send_count(company: @company, **params)
      post headcount_company_path(@lunch, company), params: params
    end

    def person(name, rol, gender, **attributes)
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, **attributes)
    end

    def account(participant)
      User.find_by(participant: participant) ||
        User.create!(email_address: "#{participant.first_name.downcase}@example.com", password: "Prueba123!", participant: participant)
    end
end
