require "application_system_test_case"

class AgendaPlaceTest < ApplicationSystemTestCase
  test "coordination puts the pin where they tap and then the activity opens there" do
    lunch = Activity.create!(title: "Almuerzo", category: :comida, date: Rails.configuration.x.event_start_on.to_s,
                             start_time: "12:00", end_time: "13:00", location: "Comedor")
    sign_in_as(users(:one))
    reduce_motion
    resize_to_mobile
    visit agenda_path(date: lunch.day, view: "dia", activity_id: lunch.id)
    click_on "Ubicar en el mapa"
    assert_button "Guardar", disabled: true

    viewport = find("[data-hotel-map-target=viewport]")
    viewport.click(x: -60, y: -90)
    assert_button "Guardar", disabled: false
    first = pin
    viewport.click(x: 150, y: -114)
    assert_text "Punto marcado"
    placed = pin
    assert_not_equal first, placed
    click_on "Guardar"

    click_on "Ver en el mapa"
    assert_selector "[data-page-header]", text: "Comedor"
    assert_equal placed, pin
    assert_no_selector "[data-fullscreen]"
    assert_no_button "Guardar"
    first("[data-page-header] a").click
    assert_selector "dialog[open]", text: "Almuerzo"
  end

  private
    def pin
      find(".hotel-map-pin").then { |node| [ node["data-x"].to_f, node["data-y"].to_f ] }
    end
end
