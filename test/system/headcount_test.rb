require "application_system_test_case"

class HeadcountTest < ApplicationSystemTestCase
  setup do
    @lunch = Activity.create!(title: "Almuerzo", category: :comida, date: Rails.configuration.x.event_start_on.to_s,
                              start_time: "12:00", end_time: "13:00", headcount: true)
    company = Company.create!(name: "Compañía 990", number: 990)
    carla, @juan = [ [ "Carla", "M", "consejero" ], [ "Juan", "H", "joven" ] ].map do |name, gender, rol|
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, company_id: company.id)
    end
    sign_in_as(User.create!(email_address: "carla@example.com", password: "Prueba123!", participant: carla), password: "Prueba123!")
    reduce_motion
    resize_to_mobile
    visit agenda_path(date: @lunch.day, view: "dia", activity_id: @lunch.id)
  end

  test "the counselor says who is missing and then that everyone is there, without leaving the sheet" do
    within("[data-agenda-sheet-dialog][open]") do
      find("summary", text: "Falta alguien").click
      assert_button "Avisar quién falta", disabled: true
      check "Juan Prueba"
      click_on "Avisar que falta 1"
      assert_selector "[data-headcount-status=faltan]", text: "Juan Prueba"
      click_on "Ya estamos completos"
      assert_selector "[data-headcount-status=completa]"
    end
    assert_empty Headcount.sole.missing_ids
  end

  test "without signal it waits in the phone and is sent when it's back" do
    page.execute_script("window.realFetch = window.fetch; window.fetch = () => Promise.reject(new TypeError('sin señal'))")
    click_on "Estamos completos"
    assert_text "Guardado en este teléfono"
    assert_equal 0, Headcount.count

    page.execute_script("window.fetch = window.realFetch; window.dispatchEvent(new Event('online'))")
    assert_eventually { Headcount.count == 1 }
    assert_selector "#flash-messages", text: "quedó guardado sin señal"
  end
end
