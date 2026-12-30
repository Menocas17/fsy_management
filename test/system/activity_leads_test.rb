require "application_system_test_case"

class ActivityLeadsTest < ApplicationSystemTestCase
  setup do
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Juegos", category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00", company_lead: :consejeros)
    company = Company.create!(name: "Prueba", number: 990)
    carla, @pedro = [ [ "Carla", "M" ], [ "Pedro", "H" ] ].map do |name, gender|
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: "consejero", company_id: company.id)
    end
    user = User.create!(email_address: "carla@example.com", password: "Prueba123!", participant: carla)
    page.current_window.resize_to(412, 892)
    sign_in_as(user, password: "Prueba123!")
    reduce_motion
  end

  teardown { page.current_window.resize_to(1400, 1400) }

  test "choosing in the activity marks it in the agenda, and tapping again leaves it free" do
    visit agenda_path(date: @day, view: "dia", activity_id: @activity.id)
    find("[data-activity-lead] label", text: "Carla").click
    assert_selector "[data-agenda-leads-target=badge]:not([hidden])", text: "Te toca", visible: :all
    find("[data-activity-lead] label", text: "Pedro").click
    assert_selector "[data-agenda-leads-target=badge][hidden]", visible: :all, minimum: 1
    assert_no_selector "[data-agenda-leads-target=badge]:not([hidden])", visible: :all
    assert_eventually { ActivityLead.count == 1 }
    assert_equal @pedro.id, ActivityLead.sole.participant_id

    find("[data-activity-lead] label", text: "Pedro").click
    assert_no_selector "[data-activity-lead] input:checked", visible: :all
    assert_eventually { ActivityLead.none? }
  end

  test "without signal the choice goes back and says so" do
    visit activity_leads_path
    page.execute_script("window.fetch = () => Promise.reject(new TypeError('sin señal'))")
    find("label", text: "Pedro").click
    assert_selector "#flash-messages [role=alert]"
    assert_no_selector "input:checked", visible: :all
  end
end
