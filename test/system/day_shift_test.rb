require "application_system_test_case"

class DayShiftTest < ApplicationSystemTestCase
  test "the preview follows what is chosen and one tap shifts the day" do
    day = Rails.configuration.x.event_start_on
    lunch, dinner = [ [ "Almuerzo", "12:00", "13:00" ], [ "Cena", "18:00", "19:00" ] ].map do |title, from, to|
      Activity.create!(title: title, category: :comida, date: day.to_s, start_time: from, end_time: to)
    end
    sign_in_as(users(:one))
    reduce_motion
    resize_to_mobile
    visit agenda_path(date: day, view: "dia", activity_id: lunch.id)
    click_on "Correr el horario desde aquí"

    assert_text "12:10 pm – 1:10 pm"
    fill_in "Motivo", with: "Se alargó la clase"
    find("label", text: /\A15\z/).click
    assert_text "12:15 pm – 1:15 pm"
    check "No mover Cena"
    assert_selector "[data-shift-row=fija]", text: "Cena"
    assert_field "Motivo", with: "Se alargó la clase"
    click_on "Atrasar 15 minutos y avisar"

    assert_text "Se envió una sola alerta"
    assert_equal [ 15, 0 ], [ lunch.reload.starts_at.min, dinner.reload.starts_at.min ]
    assert_match "Se alargó la clase", Alert.recent.first.body
  end
end
