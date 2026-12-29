require "application_system_test_case"

class AgendaPresentationTest < ApplicationSystemTestCase
  setup do
    monday = Rails.configuration.x.event_start_on
    create_activity("Orientación del staff", monday - 1, "14:00", "15:00")
    create_activity("Desayuno", monday, "06:00", "07:00")
    create_activity("Reunión de consejeros", monday, "07:10", "07:50", audience: :por_roles, target_roles: %w[consejero])
    create_activity("Orientación", monday, "15:00", "16:00", counselors_notes: "Siéntense con su compañía", youth_notes: "Trae tu libreta")
    sign_in_as(users(:one))
    visit agenda_path(date: monday, view: "dia")
    click_on "Presentar"
  end

  test "it advances with the keyboard, jumps by day and shows only the chosen group's notes" do
    click_on "Empezar"
    assert_selector "h2", text: "Lunes 11 de enero"

    press :right
    assert_selector "h2", text: "Desayuno"
    assert_text "Sigue 7:10 am · Reunión de consejeros"
    press :space
    assert_selector "h2", text: "Reunión de consejeros"
    press :page_down
    assert_selector "h2", text: "Orientación"
    assert_no_text "Siéntense con su compañía"

    select "Consejeros", from: "Para"
    assert_text "Siéntense con su compañía"
    assert_no_text "Trae tu libreta"

    select "Jóvenes", from: "Para"
    assert_text "Trae tu libreta"
    assert_no_text "Siéntense con su compañía"
    assert_no_button "Domingo 10 de enero"
    press :left
    assert_selector "h2", text: "Desayuno"

    press :up
    assert_selector "h2", text: "Lunes 11 de enero"
    assert_no_text "Reunión de consejeros"
  end

  test "a reload comes back to the same slide and group" do
    click_on "Empezar"
    select "Consejeros", from: "Para"
    click_on "Orientación"
    assert_text "Siéntense con su compañía"

    page.driver.browser.navigate.refresh
    assert_selector "h2", text: "Orientación"
    assert_text "Siéntense con su compañía"

    click_on "Salir de la presentación"
    assert_current_path agenda_path(date: Rails.configuration.x.event_start_on)
  end

  private
    def create_activity(title, day, start_time, end_time, **attributes)
      Activity.create!(title: title, category: :actividad, date: day.to_s, start_time: start_time, end_time: end_time, **attributes)
    end

    def press(key)
      page.driver.browser.action.send_keys(key).perform
    end
end
