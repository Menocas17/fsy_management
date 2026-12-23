require "test_helper"

class DashboardsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as(users(:one)) }

  test "renders the hero and the headline totals" do
    get dashboard_path

    assert_response :success
    assert_select "h1", text: /Inicio/
    assert_select "[data-controller='countdown'][data-countdown-starts-at-value]", text: /Faltan para el inicio/
    assert_select "[data-countdown-target='days']"
    assert_includes response.body, "Comienza el domingo 10 de enero de 2027" # el día del staff
    assert_select "[data-kpi='total_jovenes']", text: "1"
    assert_select "[data-kpi='total_staff']", text: "1"
    assert_select "[data-kpi='total_participants']", text: "2"
  end

  test "shows the new-participant shortcut to admins" do
    get dashboard_path

    assert_select "a[href='#{new_participant_path}']", text: /Nuevo participante/
  end

  test "the QR shortcut sits next to it and opens the scanner" do
    get dashboard_path

    assert_select "a[data-shortcut='qr'][href='#{scan_path}']", text: /Escanear QR/
    assert_select "a[data-shortcut='my-company']", false
    assert_select "[data-shortcut='my-qr']", false
  end

  test "a consejero gets their company, their own code and a badge scanner, but not registration" do
    company = Company.create!(number: 7)
    Membership.create!(associable: company, participant: participants(:maria))
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get dashboard_path

    assert_select "a[data-shortcut='my-company'][href='#{company_path(company, volver: dashboard_path)}']", text: /Ver mi compañía/
    assert_select "a[href='#{new_participant_path}']", false
    assert_select "a[data-shortcut='qr'][href='#{scan_path}']", text: /Escanear gafete/
    assert_select "a[href='#{checkins_path}']", false
    assert_select "button[data-shortcut='my-qr']", text: /Mi código QR/
    assert_select "dialog[data-dialog-name='qr']", text: /#{participants(:maria).full_name}/
  end

  test "an auxiliar is sent to their auxiliar company instead" do
    auxiliar = participants(:maria).dup
    auxiliar.update!(rol: :auxiliar, first_name: "Ana")
    auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar 1")
    Membership.create!(associable: auxiliar_company, participant: auxiliar)
    sign_in_as(User.create!(email_address: "ana@fsy.com", password: "Auxiliar1!", participant: auxiliar))

    get dashboard_path

    assert_select "a[data-shortcut='my-company'][href='#{auxiliar_company_path(auxiliar_company, volver: dashboard_path)}']"
  end

  test "someone without a company gets no shortcut at all" do
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))

    get dashboard_path

    assert_select "a[data-shortcut='my-company']", false
    assert_select "a[href='#{new_participant_path}']", false
    assert_select "button[data-shortcut='my-qr']", 1, "su propio código sí lo tiene"
  end

  test "the hero shows the FSY lockup, with the pill as its small-screen stand-in" do
    get dashboard_path

    assert_select "[data-hero-lettering][class*='lg:block']", 1
    assert_select "span[class*='lg:hidden']", text: /FSY 2026 · Managua-Caribe/
  end

  test "every card heading carries its own icon tile" do
    travel_to Time.zone.local(2026, 12, 20, 10) do
      get dashboard_path
    end

    # Preparación del evento, lo que viene, cocina, estaca, rol, género, tallas y edad; los tres totales no llevan cabecera.
    assert_select "section h2", 8
    %w[list-checks map-pin user-cog venus-and-mars shirt cake].each do |lucide|
      assert_select "[data-icon-tile='#{lucide}'] svg", { count: 1 }, "falta la baldosa con el icono #{lucide}"
    end
  end

  test "before the event it lists the trainings that are left and the start" do
    seed_trainings

    # Un día fijo antes de la primera capacitación: con la fecha real, la prueba se rompía el 17 de octubre.
    travel_to Date.new(2026, 10, 1) do
      get dashboard_path

      assert_select "[data-next-up]", 1
      assert_select "[data-next-item='training-2026-10-17']", text: /17 de octubre/
      assert_select "[data-next-item='training-2026-11-17']", text: /17 de noviembre/
      assert_select "[data-next-item='event']", text: /Comienza el evento/
      # El banner del teléfono lleva las mismas fechas en «Lo que sigue», en el mismo orden.
      assert_select "[data-hero-next] [data-hero-next-item]", 3 do |rows|
        assert_equal %w[training-2026-10-17 training-2026-11-17 event], rows.map { |row| row["data-hero-next-item"] }
      end
      assert_select "[data-next-item='training-2026-12-17']", 0, "solo las dos próximas capacitaciones"
    end
  end

  test "a training that already happened drops off the list" do
    seed_trainings

    travel_to Date.new(2026, 10, 18) do
      get dashboard_path

      assert_select "[data-next-item='training-2026-10-17']", 0
      assert_select "[data-next-item='training-2026-11-17']", 1
      assert_select "[data-next-item='training-2026-12-17']", 1, "entra la siguiente de la fila"
    end
  end

  test "during the event week the countdown gives way to «Ahora»: what is on and what follows" do
    day = Rails.configuration.x.event_start_on + 1
    [ [ "Desayuno", "07:00", "08:00" ], [ "Clases FSY", "10:00", "12:00" ], [ "Cena", "18:00", "19:00" ] ].each do |title, from, to|
      Activity.create!(title: title, category: :comida, location: "Comedores",
                       date: day.to_s, start_time: from, end_time: to)
    end

    travel_to Time.zone.local(day.year, day.month, day.day, 6) do
      sign_in_as(users(:one)) # la sesión creada «hoy» ya venció en la fecha simulada
      get dashboard_path

      assert_select "[data-now]", 1
      assert_select "[data-countdown-target]", 0, "ya no hay cuenta regresiva"
      assert_select "[data-now-day]", text: /Día 2 · martes 12 de enero/
      assert_select "[data-now-free]", text: /Sin actividad en este momento.*Desayuno.*Empieza en 1 h/m
      assert_select "[data-now-next-item]", 2 do |rows|
        assert_equal %w[Clases\ FSY Cena], rows.map { |row| row.at_css(".line-clamp-2").text.strip }
      end
      assert_select "[data-next-up]", 0, "lo que viene ya está arriba"
    end

    travel_to Time.zone.local(day.year, day.month, day.day, 10, 30) do
      sign_in_as(users(:one))
      get dashboard_path

      assert_select "[data-now-activity]", text: /Ahora.*Clases FSY.*Termina en 1 h 30 min/m
      assert_select "[data-now-next-item]", { count: 1, text: /Cena/ }
    end
  end

  test "before the event week the countdown stays" do
    travel_to Time.zone.local(2026, 12, 20, 10) do
      sign_in_as(users(:one))
      get dashboard_path

      assert_select "[data-now]", 0
      assert_select "[data-countdown-target='days']", 1
    end
  end

  test "the stake, age and gender charts count only the jóvenes" do
    participants(:maria).update!(stake: Participant::OTHER_STAKE, other_stake: "Estaca Managua Sur")

    get dashboard_path

    assert_includes response.body, "Jóvenes por estaca"
    refute_includes response.body, "Otras estacas", "a counselor from another stake is not in the stake chart"
    facade = DashboardFacade.new
    assert_equal({ "Bello Horizonte" => 1 }, facade.count_by_stake)
    assert_equal({ 20 => 1 }, facade.participants_by_age)
    assert_equal [ 1, 0 ], [ facade.male_count, facade.female_count ]
  end

  test "kitchen and infirmary see what each ficha needs, ignoring the ninguna answers" do
    participants(:juan).update!(medical_information: "Alérgico al maní", diet: "Sin restricciones")
    participants(:maria).update!(rol: :joven, medical_information: "Ninguna", diet: "Vegetariana")

    get dashboard_path

    assert_select "[data-care-count='medical_information']", { text: "1" }, "«Ninguna» no cuenta"
    assert_select "[data-care-count='diet']", { text: "1" }, "«Sin restricciones» no cuenta como dieta especial"
  end

  test "the totals and the kitchen figures are doors into their lists" do
    get dashboard_path

    assert_select "a[data-kpi-link='total_jovenes'][href='#{participants_path}']"
    assert_select "a[data-kpi-link='total_staff'][href='#{staff_participants_path}']"
    Participant::CARE_FILTERS.each_key do |care|
      assert_select "a[data-care-link='#{care}'][href='#{participants_path(care: care)}']"
    end
  end

  test "a consejero sees the agenda card but not the kitchen one" do
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get dashboard_path

    assert_response :success
    assert_select "[data-care]", 0
    assert_select "[data-next-up]", 1, "la agenda sí la ve todo el mundo"
  end

  # Estaca y rol se dibujan en el servidor (ColumnChartComponent, DonutChartComponent): el inicio del teléfono no
  # carga ApexCharts. Las de análisis (edad) siguen con ApexCharts.
  test "draws the stake and role charts on the server and mounts ApexCharts only for the analysis ones" do
    get dashboard_path

    assert_select "[data-column-chart][role='img'][aria-label^='Jóvenes por estaca']", 1
    assert_select "[data-donut-chart][role='img'][aria-label^='Distribución por rol']", 1
    assert_select "[data-controller='chart'][data-chart-kind-value='columns'][aria-label^='Jóvenes por edad']", 1
    assert_select "[data-controller='chart'] [data-chart-target='canvas']", 1
  end

  test "age and gender charts only count jóvenes, not staff" do
    get dashboard_path

    assert_select "[data-kpi='male_count']", "1"
    assert_select "[data-kpi='female_count']", "0"
    age_chart = css_select("[data-controller='chart'][aria-label^='Jóvenes por edad']").first
    assert_includes age_chart["aria-label"], "20: 1"
    refute_includes age_chart["aria-label"], "25"
  end

  # Las capacitaciones ya no son constantes: viven en la base, así que la prueba las crea.
  def seed_trainings
    Training.create!(name: "Primera capacitación", held_on: Date.new(2026, 10, 17))
    Training.create!(name: "Segunda capacitación", held_on: Date.new(2026, 11, 17))
    Training.create!(name: "Tercera capacitación", held_on: Date.new(2026, 12, 17))
  end

  test "counts shirt sizes, defaulting missing sizes to zero" do
    get dashboard_path

    assert_select "[data-shirt-size='m']", text: "1"
    assert_select "[data-shirt-size='s']", text: "1"
    assert_select "[data-shirt-size='xl']", text: "0"
  end
end
