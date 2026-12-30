require "test_helper"

class ActivityNotesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @activity = Activity.create!(title: "Noche de hogar", category: :actividad, date: Rails.configuration.x.event_start_on.to_s,
                                 start_time: "18:00", end_time: "19:00")
    @carla = person("Carla", "consejero", "M")
    @pedro = person("Pedro", "consejero", "H")
    sign_in_as account(@carla)
  end

  test "each one reads only their own notes" do
    write "Llevar la guitarra"
    assert_response :success
    get agenda_activity_path(@activity)
    assert_select "[data-own-note] textarea", text: "Llevar la guitarra"

    sign_in_as account(@pedro)
    get agenda_activity_path(@activity)
    assert_select "[data-own-note] textarea", text: ""
    assert_no_match "guitarra", response.body
  end

  test "nobody reads them through «Ver como», and they leave no trace in Historial" do
    assert_no_difference -> { AuditLog.count } do
      write "Privado de Carla"
    end
    sign_in_as users(:one)
    post view_as_path, params: { participant_id: @carla.id }
    get agenda_activity_path(@activity)
    assert_response :success
    assert_select "[data-role-note], [data-own-note]", false
    assert_no_match "Privado de Carla", response.body
  end

  test "a joven has no notes" do
    sign_in_as account(person("Juan", "joven", "H"))
    get agenda_activity_path(@activity)
    assert_select "[data-own-note]", false
    assert_no_difference -> { ActivityNote.count } do
      write "Hola"
    end
  end

  test "a text that knew the last version replaces it; one that didn't keeps both" do
    write "Uno"
    version = response.parsed_body["version"]
    write "Dos", base: version
    assert_equal "Dos", note.body

    write "Desde otro teléfono", base: version
    assert_equal "Dos\n\nDesde otro teléfono", response.parsed_body["text"]

    write note.body, base: version
    assert_equal "Dos\n\nDesde otro teléfono", note.body, "repetir el envío no lo duplica"

    write "", base: note.version
    assert_equal "", note.body
  end

  test "deleting the activity takes its notes, and the phone is told it's gone" do
    write "Uno"
    @activity.destroy
    assert_equal 0, ActivityNote.count
    write "Dos"
    assert_response :not_found
  end

  private
    def write(text, base: "")
      put activity_note_path(@activity), params: { note_text: text, base: base }, as: :json
    end

    def note
      ActivityNote.find_by!(activity: @activity, participant: @carla)
    end

    def person(name, rol, gender)
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@example.com", password: "Prueba123!", participant: participant)
    end
end
