require "application_system_test_case"

class MealScannerTest < ApplicationSystemTestCase
  setup do
    MealScanning.set!(true)
    starts = Rails.configuration.x.event_start_on.in_time_zone.change(hour: 12)
    @lunch = Activity.create!(title: "Almuerzo", category: :comida, starts_at: starts, ends_at: starts + 80.minutes)
    company = Company.create!(number: 3, dining_hall: "salon_nicaragua")
    @joven = Participant.create!(first_name: "Andrea", last_name: "Chavarría", age: 15, stake: "villa_flor", shirt_number: "s", gender: "M", rol: "joven")
    @joven.update_columns(code: "P-0421", company_id: company.id, medical_info: { diet: "Sin gluten" })
    sign_in_as(users(:one))
    emulate_phone
    visit meal_scanner_path(@lunch)
    assert_text "Falta 1 plato de dieta"
  end

  test "someone without a badge is found by name, with their diet and their hall" do
    select_hall "salon_las_americas"
    serve
    within("[data-meal-scanner-target=card]") do
      assert_text(/pasa a la fila/i)
      assert_text "Al final de la fila dice su código: P-0421"
      assert_text "Dieta: Sin gluten"
      assert_text "Le toca Salón Nicaragua"
    end
    assert_selector "[data-arrived]", text: "1"
    assert_no_text "Falta 1 plato de dieta"
    assert_eventually { MealServing.plate.count == 1 }

    search
    within("[data-code-dialog]") do
      assert_text "Ya pasó"
      assert_no_button "Pasar a la fila"
      click_on "Cerrar"
    end

    within("[data-last-scan]") { click_on "Anular" }
    assert_selector "[data-arrived]", text: "0"
    assert_eventually { MealServing.none? }
    assert_no_selector "[data-missing-diets]"
    select_hall "salon_nicaragua"
    assert_text "Falta 1 plato de dieta"
  end

  test "plates given without signal are sent from any page when it's back" do
    page.execute_script("window.fetch = () => Promise.reject(new TypeError('sin red'))")
    serve
    assert_text "1 sin sincronizar"
    assert_equal 0, MealServing.count

    visit meals_path
    assert_eventually { MealServing.sole.participant == @joven }
  end

  test "whoever has no ficha is counted with a reason" do
    click_on "Sin ficha"
    within("[data-guest-dialog]") do
      fill_in "Platos", with: 6
      fill_in "Para quién", with: "Matrimonios del área"
      click_on "Agregar"
    end
    assert_selector "[data-arrived]", text: "6"
    assert_eventually { MealServing.guest.sum(:quantity) == 6 }
  end

  test "at the end of the line the hotel gives the plate with the code alone" do
    page.execute_script("localStorage.clear()")
    MealServing.register(meal: Meal.for!(@lunch), station: :food, participant: @joven, kind: :plate, client_token: "a", recorded_at: Time.current, recorded_by: nil, recorded_by_name: "Carla")
    page.driver.browser.manage.delete_all_cookies
    User.create!(hotel_name: "Cocina", email_address: "cocina@hotel.test", password: "Password1!")
    visit new_session_path
    fill_in "Correo electrónico", with: "cocina@hotel.test"
    fill_in "Contraseña", with: "Password1!"
    click_on "Entrar"
    assert_current_path agenda_path, ignore_query: true
    visit hotel_meal_scanner_path(@lunch)
    assert_text "Falta 1 plato de dieta"
    click_on "Código"
    fill_in "Código del gafete", with: "421"
    click_on "Entregar plato"
    within("[data-meal-scanner-target=card]") do
      assert_text(/entregar plato/i)
      assert_text "P-0421"
      assert_text "Dieta: Sin gluten"
      assert_no_text "Todavía no aparece"
    end
    assert_no_text "Andrea"
    assert_eventually { Meal.sole.scans[:both] == 1 }
  end

  private
    def select_hall(key)
      page.execute_script("const s = document.getElementById('meal_hall'); s.value = '#{key}'; s.dispatchEvent(new Event('change', { bubbles: true }))")
    end

    def search
      click_on "Sin gafete"
      fill_in "Nombre o código del gafete", with: "chavarria"
    end

    def serve
      search
      click_on "Pasar a la fila"
    end
end
