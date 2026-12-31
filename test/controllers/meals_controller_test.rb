require "test_helper"

class MealsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @day = Rails.configuration.x.event_start_on + 1
    @lunch = meal_activity("Almuerzo", @day, 12)
    @cook = account(person("logistica", "Carla", logistics_area: LogisticsArea.create!(name: "Alimentación", food: true, menu_button: "comidas")))
    @hotel = User.create!(hotel_name: "Cocina", email_address: "cocina@hotel.test", password: User.random_password)
    @joven = participants(:juan)
    @total = Participant.coming.count
  end

  test "only whoever handles the meals opens them" do
    sign_in_as account(person("logistica", "Luis"))
    [ meals_path, meal_path(@lunch), meal_diets_path, meal_scanner_path(@lunch) ].each do |path|
      get path
      assert_redirected_to dashboard_path, path
    end
    get meal_roster_path(@lunch), as: :json
    assert_response :forbidden

    sign_in_as @cook
    get meals_path
    assert_response :success
    assert_select "[data-bottom-nav] a[href='#{meals_path}']"
    assert_select "[data-meal='#{@lunch.id}'] [data-meal-people]", text: Participant.coming.count.to_s
  end

  test "the number they write is the one the hotel sees" do
    sign_in_as @cook
    patch meal_path(@lunch), params: { planned: @total + 6, planned_note: "Matrimonios del área" }
    assert_not @lunch.reload.meal.confirmed?
    patch meal_path(@lunch), params: { planned: @total + 6, confirmar: "1" }
    assert_equal [ "Carla Prueba", @total ], [ @lunch.reload.meal.confirmed_by_name, @lunch.meal.confirmed_for ]
    assert AuditLog.comidas.exists?

    sign_in_as @hotel
    get hotel_summary_path
    assert_select "[data-meal='#{@lunch.id}']", text: /Confirmado.*#{@total + 6}/m

    person("joven", "Nueva")
    sign_in_as @cook
    get meal_path(@lunch)
    assert_select "[data-meal-outdated]"
    assert_equal @total + 6, @lunch.reload.meal.planned

    patch meal_path(@lunch), params: { planned: "muchos", confirmar: "1" }
    assert_match "Escribe cuántos platos", flash[:alert]
    patch meal_path(@lunch), params: { restablecer: "1" }
    assert_nil @lunch.reload.meal.planned
    assert_not @lunch.meal.confirmed?
  end

  test "the meal closes when both sides agree, with a reason if it doesn't add up" do
    travel_to at(12, 30) do
      sign_in_as @hotel
      patch hotel_meal_path(@lunch), params: { prepared: 709, leftover: 50 }
      sign_in_as @cook
      patch meal_served_path(@lunch), params: { served_by_hand: 652 }
      get meal_path(@lunch)
      assert_select "[data-meal-gap]", text: /hay 7 platos sin explicar/

      patch meal_closing_path(@lunch)
      assert_match "anota por qué", flash[:alert]
      patch meal_closing_path(@lunch), params: { closing_note: "Se cayó una bandeja" }
      sign_in_as @hotel
      patch close_hotel_meal_path(@lunch)
      assert_predicate @lunch.reload.meal, :closed?

      patch hotel_meal_path(@lunch), params: { prepared: 709, leftover: 57 }
      assert_not @lunch.reload.meal.closed?, "changing a figure asks both to confirm again"
      assert_nil @lunch.meal.food_closed_at
    end
  end

  test "a meal can't be closed before it starts" do
    sign_in_as @hotel
    patch hotel_meal_path(@lunch), params: { prepared: 10, leftover: 0 }
    patch close_hotel_meal_path(@lunch)
    assert_match "cuando empiece", flash[:alert]
  end

  test "only the superadmin turns the badges on" do
    sign_in_as account(person("director", "Dora"))
    patch meal_scanning_settings_path, params: { activar: "1" }
    assert_not MealScanning.enabled?
    sign_in_as users(:one)
    patch meal_scanning_settings_path, params: { activar: "1" }
    assert MealScanning.enabled?
    get settings_path
    assert_select "#settings-meals button[role=switch][aria-checked=true]"
  end

  test "a plate is delivered only when both ends of the line scanned it" do
    MealScanning.set!(true)
    maria = participants(:maria)
    travel_to at(12, 10) do
      sign_in_as @cook
      scan({ client_token: "a", participant_id: @joven.id }, { client_token: "b", participant_id: maria.id }, { client_token: "c", kind: "guest", quantity: 6, note: "Área" })
      assert_equal 8, response.parsed_body["arrived"]
      assert_equal 0, @lunch.reload.meal.served
      get meal_path(@lunch)
      assert_select "[data-single-scan-people] li", 2
      assert_select "[data-single-scan-people] li", text: /Falta el escaneo del hotel/, count: 2

      sign_in_as @hotel
      scan({ client_token: "h", participant_id: @joven.code || @joven.id }, { client_token: "i", kind: "guest", quantity: 5, note: "Área" }, at_hotel: true)
      assert_equal [ 6, [ @joven.id ] ], [ response.parsed_body["arrived"], response.parsed_body["served"].keys ]
      assert_equal [ @joven.id, maria.id ].sort, response.parsed_body["passed"].sort
      assert_equal({ both: 6, food: 2, hotel: 0 }, @lunch.reload.meal.scans)
      get hotel_meal_path(@lunch)
      assert_select "[data-single-scans]", text: /2 solo de Alimentación/

      assert_equal %w[void_missing], scan({ kind: "void", client_token: "v", target_token: "a" }, at_hotel: true)
      assert_equal %w[voided], scan({ kind: "void", client_token: "v", target_token: "h" }, at_hotel: true)
      assert_equal({ both: 5, food: 3, hotel: 0 }, @lunch.reload.meal.scans)
    end
  end

  test "repeats and doubles are told apart" do
    MealScanning.set!(true)
    travel_to at(12, 10) do
      sign_in_as @cook
      assert_equal %w[registered registered], scan({ client_token: "a", participant_id: @joven.id }, { client_token: "a", participant_id: @joven.id })
      assert_equal %w[duplicate], scan({ client_token: "b", participant_id: @joven.id })
      assert_equal %w[registered], scan({ client_token: "c", participant_id: @joven.id, kind: "repeat" })
      assert_equal %w[invalid unknown], scan({ client_token: "e", kind: "guest", quantity: 2 }, { client_token: "f", participant_id: "nadie" })
      assert_equal 3, response.parsed_body["arrived"]

      assert_equal %w[voided], scan({ kind: "void", client_token: "v", target_token: "a" })
      assert_equal %w[plate repeat], MealServing.where(participant: @joven).order(:kind).map(&:kind)
    end
  end

  test "the hotel's scanner carries codes and diets, never a name" do
    MealScanning.set!(true)
    @joven.update_columns(code: "P-0421", medical_info: { diet: "Celíaca" })
    travel_to at(12, 10) do
      sign_in_as @hotel
      get hotel_meal_scanner_path(@lunch)
      assert_response :success
      get hotel_meal_roster_path(@lunch), as: :json
      assert_equal({ "id" => @joven.id, "name" => "P-0421", "code" => "P-0421", "diet" => "Celíaca" }, response.parsed_body["people"].find { |card| card["id"] == @joven.id })
      assert_no_match(/#{@joven.first_name}|#{@joven.last_name}/, response.body)
      get meal_roster_path(@lunch), as: :json
      assert_response :redirect

      sign_in_as @cook
      get hotel_meal_roster_path(@lunch), as: :json
      assert_not_equal 200, response.status
    end
  end

  test "what was scanned while it was on still enters, and nothing outside its hours" do
    MealScanning.set!(true)
    travel_to(at(12, 10)) { MealScanning.set!(false) }
    travel_to at(12, 40) do
      sign_in_as @cook
      get meal_scanner_path(@lunch)
      assert_redirected_to meal_path(@lunch)
      assert_equal %w[registered closed], scan({ client_token: "a", participant_id: @joven.id, recorded_at: at(12, 5).iso8601 },
                                              { client_token: "b", participant_id: participants(:maria).id, recorded_at: at(12, 30).iso8601 })
    end
    MealScanning.set!(true)
    travel_to(at(18, 0)) do
      sign_in_as @cook
      assert_equal %w[closed], scan({ client_token: "c", participant_id: @joven.id })
      get meal_roster_path(@lunch), as: :json
      assert_response :forbidden
    end
  end

  test "what is scanned before the event is only a trial" do
    MealScanning.set!(true)
    sign_in_as @cook
    travel_to(Rails.configuration.x.staff_start_on.in_time_zone.change(hour: 12) - 3.days) do
      sign_in_as @cook
      assert_equal %w[registered], scan({ client_token: "a", participant_id: @joven.id })
      assert_equal 1, response.parsed_body["arrived"]
    end
    travel_to(at(12, 10)) do
      sign_in_as @cook
      get meal_progress_path(@lunch), as: :json
      assert_equal [ 0, {} ], response.parsed_body.values_at("arrived", "served")
      assert_equal %w[registered], scan({ client_token: "b", participant_id: @joven.id })
    end
  end

  test "the list has the diets, and only the staff when only the staff eats" do
    MealScanning.set!(true)
    @joven.update_columns(medical_info: { diet: "Celíaca" })
    sunday = meal_activity("Cena", Rails.configuration.x.staff_start_on, 17)
    travel_to(at(12, 10)) do
      sign_in_as @cook
      get meal_roster_path(@lunch), as: :json
      assert_equal "Celíaca", response.parsed_body["people"].find { |card| card["id"] == @joven.id }["diet"]
      assert_equal "no-store", response.headers["Cache-Control"]
    end
    travel_to(sunday.starts_at) do
      sign_in_as @cook
      get meal_roster_path(sunday), as: :json
      assert_not_includes response.parsed_body["people"].pluck("id"), @joven.id
      assert_equal %w[unknown], scan({ client_token: "z", participant_id: @joven.id }, meal: sunday)
    end
  end

  test "the closed jóvenes stay out of the diets and the trial" do
    MealScanning.set!(true)
    CompanyReveal.close_jovenes!
    @joven.update_columns(medical_info: { diet: "Celíaca" })
    sign_in_as @cook
    get meal_diets_path
    assert_no_match(/Celíaca/, response.body)
    travel_to(Rails.configuration.x.staff_start_on.in_time_zone.change(hour: 12) - 3.days) do
      sign_in_as @cook
      get meal_roster_path(@lunch), as: :json
      assert_not_includes response.parsed_body["people"].pluck("id"), @joven.id
    end
  end

  test "whoever handles the meals corrects the diet and nothing else of the ficha" do
    @joven.update_columns(medical_info: { diet: "Puede comer de todo", medical_information: "Asma" }, shirt_number: nil)
    sign_in_as @cook
    get meal_diets_path
    ficha = participant_path(@joven, volver: meal_diets_path)
    assert_select "[data-diet='#{@joven.id}'] a[href='#{ficha}']", text: @joven.full_name
    assert_select "[data-diet='#{@joven.id}'] a[href='#{meal_diet_path(@joven, volver: meal_diets_path)}']"
    get ficha
    assert_select "[data-correct-diet][href='#{meal_diet_path(@joven, volver: ficha)}']"
    get meal_diet_path(@joven, volver: meal_diets_path)
    assert_select "textarea[name=diet]", text: "Puede comer de todo"

    assert_no_difference("AuditLog.count") { patch meal_diet_path(@joven), params: { diet: " Puede comer de todo " } }
    assert_difference("AuditLog.participantes.count", 1) do
      patch meal_diet_path(@joven), params: { volver: meal_diets_path, quitar: "1", diet: "x", first_name: "Otro", participant: { first_name: "Otro", medical_information: "Nada" } }
    end
    assert_redirected_to meal_diets_path
    assert_equal [ nil, "Asma", "Juan" ], [ @joven.reload.diet, @joven.medical_information, @joven.first_name ]
    assert_no_match(/comer de todo/, AuditLog.participantes.last.summary)

    patch participant_path(@joven), params: { participant: { diet: "Vegana" } }
    assert_nil @joven.reload.diet
    get edit_participant_path(@joven)
    assert_response :redirect
  end

  test "nobody else corrects a diet, nor anyone a closed joven's" do
    @joven.update_columns(medical_info: { diet: "Celíaca" })
    [ account(person("logistica", "Luis")), account(person("consejero", "Coco")), @hotel, account(@joven) ].each do |user|
      sign_in_as user
      patch meal_diet_path(@joven), params: { quitar: "1" }
      assert_response :redirect
      get participant_path(@joven)
      assert_select "[data-correct-diet]", false
    end
    CompanyReveal.close_jovenes!
    sign_in_as @cook
    patch meal_diet_path(@joven), params: { quitar: "1" }
    assert_equal "Celíaca", @joven.reload.diet
  end

  test "editing from the ficha keeps the way back to the diets" do
    sign_in_as users(:one)
    ficha = participant_path(@joven, volver: meal_diets_path)
    get edit_participant_path(@joven, volver: ficha)
    assert_select "input[name=volver][value='#{ficha}']", visible: false
    patch participant_path(@joven), params: { volver: ficha, participant: { diet: "Vegetariana" } }
    assert_redirected_to ficha
  end

  test "the diets print for the kitchen" do
    @joven.update_columns(medical_info: { diet: "Celíaca" })
    sign_in_as @cook
    get meal_diets_path
    assert_select "[data-diet-hall]", text: /Celíaca/
    get meal_diets_path(format: :pdf)
    assert_equal "application/pdf", response.media_type
  end

  test "the week's figures come out as an Excel and a PDF" do
    Meal.for!(@lunch).update!(planned: 709, prepared: 709, served_by_hand: 652, leftover: 50, closing_note: "Se cayó una bandeja")
    sign_in_as @cook
    get meals_path
    assert_select "a[href='#{meals_report_path(format: :xlsx)}'], a[href='#{meals_report_path(format: :pdf)}']", 2

    travel_to(at(13, 0)) do
      sign_in_as @cook
      get meals_report_path(format: :xlsx)
      assert_equal MealsWorkbook::CONTENT_TYPE, response.media_type
      file = Tempfile.new([ "comidas", ".xlsx" ], binmode: true).tap { |temp| temp.write(response.body); temp.flush }
      sheet = Roo::Spreadsheet.open(file.path).sheet("Comidas")
      assert_equal [ @day, "Almuerzo", 709, 709, 652, 50, 7, "Por cerrar", "Se cayó una bandeja" ], sheet.row(2).values_at(0, 1, 4, 5, 6, 7, 8, 9, 10)
      assert_equal [ "Total de 1 comida con todas las cifras", 709, 709, 652, 50, 7 ], sheet.row(sheet.last_row).values_at(0, 4, 5, 6, 7, 8)
      get meals_report_path(format: :pdf)
      assert_equal "application/pdf", response.media_type
    end

    sign_in_as account(person("logistica", "Luis"))
    get meals_report_path(format: :xlsx)
    assert_redirected_to dashboard_path
  end

  private
    def at(hour, minute) = @day.in_time_zone.change(hour: hour, min: minute)

    def scan(*scans, meal: @lunch, at_hotel: false)
      post (at_hotel ? hotel_meal_scanner_path(meal) : meal_scanner_path(meal)), params: { checkins: scans.map { |one| { recorded_at: Time.current.iso8601 }.merge(one) } }, as: :json
      response.parsed_body["results"].pluck("status")
    end

    def meal_activity(title, day, hour)
      starts = day.in_time_zone.change(hour: hour)
      Activity.create!(title: title, category: :comida, starts_at: starts, ends_at: starts + 80.minutes)
    end

    def person(rol, name, **attributes)
      Participant.new(first_name: name, last_name: "Prueba", rol: rol, gender: "M", **attributes).tap { |record| record.save!(validate: false) }
    end

    def account(participant)
      User.create!(participant: participant, email_address: "#{participant.first_name.downcase}@fsy.test", password: "Password1!")
    end
end
