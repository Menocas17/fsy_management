require "test_helper"

class AgendaPresentationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @monday = Rails.configuration.x.event_start_on
    @class = Activity.create!(title: "Vivir el Evangelio", category: :clase, location: "Salón general", description: "Cada compañía en su aula.",
                              date: @monday.to_s, start_time: "10:00", end_time: "11:30",
                              logistics_notes: "Sillas listas", counselors_notes: "Lleven el manual", youth_notes: "Traigan su libreta")
    @meeting = Activity.create!(title: "Reunión del staff", category: :actividad, date: Rails.configuration.x.staff_start_on.to_s,
                                start_time: "14:00", end_time: "15:00")
  end

  test "has a slide per day and one per activity" do
    sign_in_as(users(:one))
    get agenda_presentation_path(fecha: @monday)

    assert_response :success
    assert_select "[data-deck-start='#{@monday.iso8601}']"
    assert_select "[data-deck-slide='dia-#{@monday.iso8601}'] h2", "Lunes 11 de enero"
    assert_select "[data-deck-slide='actividad-#{@class.id}']" do
      assert_select "h2", "Vivir el Evangelio"
      assert_select ".deck-facts", /1 h 30 min/
      assert_select "[data-deck-note]", 3
    end
  end

  test "every role note starts hidden, so nothing shows before picking who it's for" do
    sign_in_as(users(:one))
    get agenda_presentation_path

    assert_select "[data-deck-note]:not([hidden])", 0
  end

  test "a staff activity is left out for the jóvenes and for logística when it isn't theirs" do
    @meeting.update!(audience: :por_roles, target_roles: %w[consejero auxiliar])
    sign_in_as(users(:one))
    get agenda_presentation_path

    assert_select "[data-deck-slide='actividad-#{@meeting.id}'][data-deck-groups='general consejeros']"
    assert_select "[data-deck-slide='actividad-#{@class.id}'][data-deck-groups='general logistica consejeros jovenes']"
  end

  test "a consejero presents without reading the notes of logística" do
    counselor = Participant.consejero.first
    user = User.find_by(participant: counselor) || User.create!(email_address: "consejero.agenda@fsy.com", password: "Consejero1234!", participant: counselor)
    sign_in_as(user)
    get agenda_presentation_path

    assert_response :success
    assert_select "[data-deck-note='consejeros']", /Lleven el manual/
    assert_select "[data-deck-note='jovenes']", /Traigan su libreta/
    assert_not_includes response.body, "Sillas listas"
  end

  test "a joven neither sees the button nor opens it" do
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))
    get agenda_path
    assert_select "a[href^='#{agenda_presentation_path}']", 0

    get agenda_presentation_path
    assert_redirected_to dashboard_path
  end

  test "an odd date or an empty agenda still opens" do
    sign_in_as(users(:one))
    get agenda_presentation_path(fecha: "nada")
    assert_select "[data-deck-start='#{Rails.configuration.x.staff_start_on.iso8601}']"

    Activity.destroy_all
    get agenda_presentation_path
    assert_response :success
    assert_select "[data-deck-start]", 0
  end
end
