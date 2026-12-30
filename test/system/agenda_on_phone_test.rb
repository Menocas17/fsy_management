require "application_system_test_case"

class AgendaOnPhoneTest < ApplicationSystemTestCase
  test "opening an activity on the phone brings its detail and the notes for your role" do
    day = Rails.configuration.x.event_start_on + 1
    activity = Activity.create!(title: "Servicio comunitario", category: :actividad, location: "La Rotonda",
                                date: day.to_s, start_time: "10:00", end_time: "12:30", youth_notes: "Llevar gorra")
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)),
               password: "Joven1234!")
    resize_to_mobile

    visit agenda_path(date: day, view: "dia")
    find("button[data-activity-id='#{activity.id}']").click
    within("[data-agenda-sheet-dialog][open]") do
      assert_selector "h2", text: "Servicio comunitario"
      assert_selector "[data-role-note='jovenes']", text: "Llevar gorra"
      assert_text "La Rotonda"
    end
  end

  test "editing an activity from its detail on the phone opens the edit page" do
    day = Rails.configuration.x.event_start_on + 1
    activity = Activity.create!(title: "Servicio comunitario", category: :actividad, location: "La Rotonda",
                                date: day.to_s, start_time: "10:00", end_time: "12:30")
    sign_in_as(users(:one))
    resize_to_mobile

    visit agenda_path(date: day, view: "dia")
    find("button[data-activity-id='#{activity.id}']").click
    within("[data-agenda-sheet-dialog][open]") { click_on "Editar" }

    assert_current_path edit_activity_path(activity)
    assert_no_text "Content missing"
    assert_field with: "Servicio comunitario"
  end

  test "the sheet comes back when returning from the manual, and stays closed once closed" do
    day = Rails.configuration.x.event_start_on + 1
    activity = Activity.create!(title: "Servicio comunitario", category: :actividad, lideres_manual_page: 1,
                                date: day.to_s, start_time: "10:00", end_time: "12:30")
    Manual.for(:lideres).tap { |manual| manual.file.attach(io: StringIO.new(Prawn::Document.new.render), filename: "m.pdf", content_type: "application/pdf") }.save!
    sign_in_as(users(:one))
    reduce_motion
    resize_to_mobile

    visit agenda_path(date: day, view: "dia")
    find("button[data-activity-id='#{activity.id}']").click
    find("[data-agenda-sheet-dialog][open] a[data-manual-section='lideres']").click
    assert_selector "[data-manual-reader='lideres']"
    go_back
    assert_selector "[data-agenda-sheet-dialog][open] h2", text: "Servicio comunitario"

    find("[data-agenda-sheet-dialog] button[aria-label='Cerrar']").click
    assert_no_selector "[data-agenda-sheet-dialog][open]"
    refresh
    assert_selector "button[data-activity-id='#{activity.id}']"
    sleep 0.5
    assert_no_selector "[data-agenda-sheet-dialog][open]"

    visit agenda_path(date: day, activity_id: activity.id)
    assert_selector "[data-agenda-sheet-dialog][open] [data-manual-section='lideres']"
  end
end
