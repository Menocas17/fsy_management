require "application_system_test_case"

class AlertRecipientsTest < ApplicationSystemTestCase
  test "searching someone by name picks them, marks «Personas específicas» and only they get the alert" do
    sign_in_as(users(:one))
    visit new_alert_path

    fill_in "Título", with: "Pasa por la bodega"
    fill_in "Mensaje", with: "Te esperan los gafetes."
    fill_in "Buscar personas", with: "maria gar"
    within("[data-participant-picker-target=results]") { click_on "María García" }

    assert_checked_field "Personas específicas"
    within("[data-participant-picker-target=selected]") { assert_text "María García" }
    click_on "Enviar alerta"

    assert_text "Alerta enviada."
    assert_equal [ participants(:maria).id ], Alert.recent.first.recipient_ids
  end
end
