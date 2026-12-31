require "application_system_test_case"

class ActivityNotesTest < ApplicationSystemTestCase
  setup do
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Noche de hogar", category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00")
    @participant = Participant.create!(first_name: "Carla", last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                                       shirt_number: "m", gender: "M", rol: "consejero")
    @user = User.create!(email_address: "carla@example.com", password: "Prueba123!", participant: @participant)
    page.current_window.resize_to(412, 892)
    sign_in_as(@user, password: "Prueba123!")
  end

  teardown { page.current_window.resize_to(1400, 1400) }

  test "what one writes saves itself and is there when the activity opens again" do
    open_activity
    fill_in "Mis notas", with: "Llevar la guitarra"
    assert_selector "[data-own-note] [role=status]", text: "Guardado"
    assert_equal "Llevar la guitarra", ActivityNote.sole.body

    open_activity
    assert_field "Mis notas", with: "Llevar la guitarra"
  end

  test "without signal the note stays on the phone and is sent when it's back" do
    open_activity
    fail_requests(true)
    fill_in "Mis notas", with: "Escrito sin señal"
    assert_selector "[data-own-note] [role=status]", text: "Guardado en este teléfono"
    assert_equal 0, ActivityNote.count

    fail_requests(false)
    page.execute_script("window.dispatchEvent(new Event('online'))")
    assert_selector "[data-own-note] [role=status]", text: "Guardado · solo tú las ves"
    assert_equal "Escrito sin señal", ActivityNote.sole.body
  end

  private
    def open_activity
      visit agenda_path(date: @day, view: "dia", activity_id: @activity.id)
      assert_selector "dialog[open] [data-own-note]"
    end

    def fail_requests(offline)
      page.execute_script(offline ? "window.realFetch = window.fetch; window.fetch = () => Promise.reject(new TypeError('sin señal'))" : "window.fetch = window.realFetch")
    end
end
