require "application_system_test_case"

class ActivityFormDialogTest < ApplicationSystemTestCase
  setup do
    @day = Activity.event_days.to_a.second
    @activity = Activity.create!(title: "Taller", category: :clase, date: @day.to_s, start_time: "10:00", end_time: "11:30")
    sign_in_as(users(:one))
    page.current_window.resize_to(1440, 900)
  end

  test "editing over the calendar shows what is wrong, saves and comes back to the same view" do
    visit agenda_path(view: "dia", date: @day)
    find("a[data-activity-id='#{@activity.id}']").click
    within("[data-agenda-sheet-dialog][open]") { click_on "Editar" }
    within("[data-activity-form-dialog][open]") do
      fill_in "Título", with: "   "
      click_button "Guardar y avisar"
      assert_selector "[role=alert]"
      fill_in "Título", with: "Taller de historia familiar"
      click_button "Guardar y avisar"
    end

    assert_text "Actividad actualizada"
    assert_no_selector "[data-activity-form-dialog][open]"
    assert_selector "[data-agenda-sheet-dialog][open] h2", text: "Taller de historia familiar"
    assert_includes page.current_url, "view=dia"
  end

  test "leaving with changes asks first, and the card is still there" do
    visit agenda_path(view: "semana")
    find("a[data-activity-id='#{@activity.id}']").click
    within("[data-agenda-sheet-dialog][open]") { click_on "Editar" }
    within("[data-activity-form-dialog][open]") do
      fill_in "Lugar", with: "Auditorio"
      click_button "Cancelar"
    end
    assert_text "¿Salir sin guardar?"
    click_button "Sí, salir"
    assert_no_selector "[data-activity-form-dialog][open]"
    assert_selector "[data-agenda-sheet-dialog][open] h2", text: "Taller"
    assert_nil @activity.reload.location.presence
  end

  test "a new activity is created over the calendar" do
    visit agenda_path(view: "semana")
    click_on "Nueva actividad"
    within("[data-activity-form-dialog][open]") do
      fill_in "Título", with: "Fogata"
      fill_in "Fecha", with: @day.strftime("%d/%m/%Y")
      click_button "Crear y avisar"
    end
    assert_text "Actividad creada"
    assert_selector "[data-agenda-sheet-dialog][open] h2", text: "Fogata"
  end
end
