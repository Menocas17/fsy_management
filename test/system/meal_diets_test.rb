require "application_system_test_case"

class MealDietsTest < ApplicationSystemTestCase
  test "correcting a diet on the phone goes to its field and back to the same place" do
    jovenes = 25.times.map do |i|
      Participant.new(first_name: "Joven#{format("%02d", i)}", last_name: "Prueba", rol: :joven, gender: "M", age: 16, shirt_number: "m",
                      stake: "bello_horizonte", ward: "la_rotonda", medical_info: { diet: "Ninguna especial" }).tap(&:save!)
    end
    sign_in_as users(:one)
    resize_to_mobile
    visit meal_diets_path
    row = find("[data-diet='#{jovenes[20].id}']")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", row)
    row.find("a[title='Editar la dieta']").click

    assert_field "Dieta", with: "Ninguna especial", focused: true
    fill_in "Dieta", with: ""
    click_on "Actualizar"

    assert_current_path meal_diets_path
    assert_no_selector "[data-diet='#{jovenes[20].id}']"
    assert_operator page.evaluate_script("document.querySelector('main').scrollTop"), :>, 500
  end
end
