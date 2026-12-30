require "test_helper"

class ActivityLeadsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @day = Rails.configuration.x.event_start_on
    @games = activity("Juegos", :consejeros)
    @devotional = activity("Devocional matutino", :joven)
    @company = Company.create!(name: "Prueba", number: 990)
    @carla = person("Carla", "consejero", "M", company_id: @company.id)
    @pedro = person("Pedro", "consejero", "H", company_id: @company.id)
    @juan = person("Juan", "joven", "H", company_id: @company.id)
  end

  test "one counselor chooses and the other sees it" do
    sign_in_as account(@carla)
    choose @games, @pedro.id
    assert_equal false, response.parsed_body["mine"]

    sign_in_as account(@pedro)
    get activity_leads_path
    assert_select "input[type=radio][checked][value='#{@pedro.id}']", 1
    get agenda_activity_path(@games)
    assert_select "[data-activity-lead] input[checked]", 1
    get agenda_path(date: @day, view: "dia")
    assert_equal [ @games.id ], mine

    choose @games, CompanyLeads::BOTH
    assert_equal true, response.parsed_body["mine"]
    choose @games, ""
    assert_equal 0, ActivityLead.count
  end

  test "only people of the company can be chosen, a counselor or a joven as the activity asks" do
    sign_in_as account(@carla)
    outsider = person("Luis", "joven", "H")
    [ [ @devotional, outsider.id ], [ @devotional, @pedro.id ], [ @devotional, CompanyLeads::BOTH ], [ @games, @juan.id ] ].each do |where, who|
      choose where, who
      assert_response :unprocessable_entity
    end
    assert_equal 0, ActivityLead.count
  end

  test "the chosen joven sees it's theirs, the rest don't" do
    sign_in_as account(@carla)
    choose @devotional, @juan.id
    assert_response :success

    sign_in_as account(@juan)
    get agenda_activity_path(@devotional)
    assert_select "[data-activity-lead]", text: /Te toca a ti/
    get agenda_path(date: @day, view: "dia")
    assert_equal [ @devotional.id ], mine
    get activity_leads_path
    assert_response :redirect
    choose @devotional, ""
    assert_equal 1, ActivityLead.count

    sign_in_as account(person("Ana", "joven", "M", company_id: @company.id))
    get agenda_activity_path(@devotional)
    assert_select "[data-activity-lead]", false
    assert_no_match "Juan", response.body
  end

  test "with the companies closed nothing tells who the partner is, and with the jóvenes closed they aren't listed" do
    sign_in_as account(@carla)
    CompanyReveal.close_jovenes!
    get activity_leads_path
    assert_response :success
    assert_no_match "Juan", response.body
    choose @devotional, @juan.id
    assert_response :unprocessable_entity

    CompanyReveal.close!
    get activity_leads_path
    assert_redirected_to my_company_path
    get agenda_activity_path(@games)
    assert_no_match "Pedro", response.body
    assert_no_difference(-> { ActivityLead.count }) { choose @games, @pedro.id }
  end

  test "whoever left the company no longer shows as chosen" do
    sign_in_as account(@carla)
    choose @devotional, @juan.id
    @juan.update!(company_id: nil)
    get activity_leads_path
    assert_select "option[selected][value='#{@juan.id}']", false
  end

  test "an auxiliar has nothing to share out, and «Ver como» only looks" do
    sign_in_as account(person("Ana", "auxiliar", "M"))
    get activity_leads_path
    assert_redirected_to agenda_path

    sign_in_as users(:one)
    post view_as_path, params: { participant_id: @carla.id }
    get activity_leads_path
    assert_select "input[type=radio]:not([disabled])", false
    assert_no_difference(-> { ActivityLead.count }) { choose @games, @carla.id }
  end

  test "coordination decides who leads without sending an alert" do
    sign_in_as users(:one)
    assert_no_difference -> { Alert.count } do
      patch activity_path(@games), params: { activity: { title: @games.title, company_lead: "joven" } }
    end
    assert @games.reload.company_lead_joven?
    assert_equal "Cambió quién dirige «Juegos» en cada compañía", AuditLog.agenda.recent.first.summary
  end

  private
    def choose(activity, who)
      put activity_lead_path(activity), params: { who: who }, as: :json
    end

    def mine
      JSON.parse(css_select("[data-agenda-leads-mine-value]").first["data-agenda-leads-mine-value"])
    end

    def activity(title, lead)
      Activity.create!(title: title, category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00", company_lead: lead)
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
