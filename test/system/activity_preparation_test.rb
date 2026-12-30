require "application_system_test_case"

class ActivityPreparationTest < ApplicationSystemTestCase
  setup do
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Noche de hogar", category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00",
                                 task_lines: "Elegir los juegos\nInvitar a orar")
    participant = Participant.create!(first_name: "Carla", last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                                      shirt_number: "m", gender: "M", rol: "consejero")
    user = User.create!(email_address: "carla@example.com", password: "Prueba123!", participant: participant)
    page.current_window.resize_to(412, 892)
    sign_in_as(user, password: "Prueba123!")
  end

  teardown { page.current_window.resize_to(1400, 1400) }

  test "marking in the activity updates the day's card" do
    visit agenda_path(date: @day, view: "dia", activity_id: @activity.id)
    within("dialog[open]") { check "Elegir los juegos" }
    assert_selector "[data-day-preparation] summary", text: "Falta 1 de 2", visible: :all
    assert_eventually { TaskCheck.where(done: true).count == 1 }
  end

  test "without signal the mark stays on the phone, over an old page, and is sent later" do
    visit agenda_path(date: @day, view: "dia")
    find("[data-day-preparation] summary").click
    page.execute_script("window.fetch = () => Promise.reject(new TypeError('sin señal'))")
    check "Invitar a orar"
    assert_selector "[data-day-preparation] summary", text: "Falta 1 de 2"
    assert_equal 0, TaskCheck.count

    visit agenda_path(date: @day, view: "dia")
    assert_selector "[data-day-preparation] summary", text: "Falta 1 de 2"
    assert_eventually { TaskCheck.where(done: true).count == 1 }
  end

  test "a box tapped before the page finished loading is sent too" do
    visit agenda_path(date: @day, view: "dia")
    page.execute_script(<<~JS)
      const card = document.querySelector("[data-day-preparation]")
      const copy = card.cloneNode(true)
      copy.querySelector("input").checked = true
      card.replaceWith(copy)
    JS
    assert_eventually { TaskCheck.where(done: true).count == 1 }
  end

  private
    def assert_eventually
      50.times { yield ? break : sleep(0.1) }
      assert yield
    end
end
