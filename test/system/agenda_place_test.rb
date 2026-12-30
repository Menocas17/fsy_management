require "application_system_test_case"

class AgendaPlaceTest < ApplicationSystemTestCase
  test "coordination locates a place from the activity and then it opens on the map" do
    lunch = Activity.create!(title: "Almuerzo", category: :comida, date: Rails.configuration.x.event_start_on.to_s,
                             start_time: "12:00", end_time: "13:00", location: "Comedor")
    sign_in_as(users(:one))
    reduce_motion
    resize_to_mobile
    visit agenda_path(date: lunch.day, view: "dia", activity_id: lunch.id)
    click_on "Ubicar en el mapa"
    assert_selector "#lugar_comedor"
    page.execute_script("const s = document.querySelector('#lugar_comedor'); s.value = '02'; s.dispatchEvent(new Event('change', { bubbles: true }))")
    click_on "Guardar lugares"

    click_on "Ver en el mapa"
    assert_selector ".hotel-map-place.is-selected[data-place='02']"
    pin, stage = %w[.hotel-map-pin [data-agenda-place]].map { |css| page.evaluate_script("(() => { const r = document.querySelector('#{css}').getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom] })()") }
    assert pin[0] > stage[0] && pin[1] > stage[1] && pin[2] < stage[2] && pin[3] < stage[3], "el lugar se ve al abrir el mapa"
    assert_no_selector "[data-fullscreen]"
    find("button[aria-label='Alejar']").click
    find("button[aria-label='Volver al lugar']").click
    first("[data-page-header] a").click
    assert_selector "dialog[open]", text: "Almuerzo"
  end
end
