require "test_helper"

class DuringEventTest < ActionDispatch::IntegrationTest
  setup do
    @branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company = Company.create!(number: 3, auxiliar_company: @branch)
    @juan = participants(:juan).tap { |joven| joven.update!(company: @company) }
    @counselor = person("Carlos", "consejero", "H")
    @company.memberships.create!(participant: @counselor)
    @user = account(@counselor)
    travel_to Time.zone.local(2027, 1, 12, 21)
    sign_in_as @user
  end

  test "the offline page opens without signing in and carries nobody's data" do
    delete session_path
    get offline_path

    assert_response :success
    assert_select "h1", "Sin conexión"
    assert_select "[data-offline-retry]", text: /Reintentar/
    assert_select "[data-offline-saved][hidden]"
    assert_select "meta[name=csrf-token]", 0, "la misma copia sirve para cualquiera"
    refute_includes response.body, "Carlos"
  end

  test "each phone saves the agenda, its own QR and the Conteo list it takes tonight" do
    get offline_pages_path, as: :json

    pages = response.parsed_body["pages"]
    assert_equal [ "agenda", "qr", "quien-dirige", "conteo-#{@company.id}-H" ], pages.pluck("key")
    assert_equal participant_qr_path(@counselor), pages.second["url"]
    assert_equal company_night_attendance_path(@company, genero: "H"), pages.fourth["url"]
    assert_equal "Conteo · Compañía 3 · hombres", pages.fourth["label"]
  end

  test "whoever takes no list saves only the agenda and the QR" do
    sign_in_as account(person("Dir", "director", "M"))
    get offline_pages_path, as: :json

    assert_equal %w[agenda qr], response.parsed_body["pages"].pluck("key")
  end

  test "the details of the whole day come together, each as its own frame and only with what that person may see" do
    today, tomorrow = [ 0, 1 ].map do |days|
      starts_at = Date.current.in_time_zone.change(hour: 9) + days.days
      Activity.create!(title: "Actividad #{days}", category: :actividad, starts_at: starts_at, ends_at: starts_at + 1.hour,
                       lideres_manual_page: 12, joven_manual_page: 5)
    end
    %w[joven lideres].each do |kind|
      Manual.for(kind).tap { |manual| manual.file.attach(io: file_fixture("manual.pdf").open, filename: "m.pdf", content_type: "application/pdf") }.save!
    end
    get offline_pages_path, as: :json
    details = response.parsed_body["pages"].first["details_url"]

    get details, as: :json
    pages = response.parsed_body["pages"]
    assert_includes pages.keys, agenda_activity_path(today)
    assert_not_includes pages.keys, agenda_activity_path(tomorrow)
    get agenda_activity_path(today)
    assert_equal response.body, pages[agenda_activity_path(today)]
    assert_includes response.body, "Manual de líderes"

    sign_in_as account(person("Joven", "joven", "H"))
    get details, as: :json
    assert_not_includes response.parsed_body["pages"][agenda_activity_path(today)], "Manual de líderes"
  end

  test "the manuals each one may read are offered to the phone, and their reader is saved only in the background" do
    %w[joven lideres].each do |kind|
      Manual.for(kind).tap { |manual| manual.file.attach(io: file_fixture("manual.pdf").open, filename: "m.pdf", content_type: "application/pdf") }.save!
    end
    get offline_pages_path, as: :json
    manuals = response.parsed_body["pages"].select { |page| page["manual"] }
    assert_equal %w[manual-joven manual-lideres], manuals.pluck("key")
    assert_equal read_manual_path(:lideres), manuals.last["url"]
    assert_equal Manual.for(:lideres).file.blob.checksum, manuals.last.dig("manual", "version")

    get read_manual_path(:lideres)
    assert_nil response.headers["X-Fsy-Offline"]
    get read_manual_path(:lideres), headers: { "X-Fsy-Warm" => "1" }
    assert_equal "1", response.headers["X-Fsy-Offline"]

    sign_in_as account(person("Joven", "joven", "H"))
    get offline_pages_path, as: :json
    assert_equal %w[manual-joven], response.parsed_body["pages"].pluck("key").grep(/manual/)
  end

  test "only the pages that work offline are marked to be saved" do
    get agenda_path
    assert_equal "1", response.headers["X-Fsy-Offline"]

    get participant_qr_path(@counselor)
    assert_equal "1", response.headers["X-Fsy-Offline"], "su propio QR"
    get participant_qr_path(@juan)
    assert_nil response.headers["X-Fsy-Offline"], "el de otro no"

    get company_night_attendance_path(@company, genero: "H")
    assert_equal "1", response.headers["X-Fsy-Offline"], "la lista que pasa"
    assert_select "form[data-night-attendance-night-value='2027-01-12'][data-night-attendance-owner-value='#{@counselor.id}']"
    assert_select "[data-night-queued][hidden]"
    get company_night_attendance_path(@company, genero: "M")
    assert_nil response.headers["X-Fsy-Offline"], "la que solo mira no"

    get dashboard_path
    assert_nil response.headers["X-Fsy-Offline"]
    assert_select "[data-controller=offline][data-offline-pages-url-value='#{offline_pages_path}'] [data-offline-banner][hidden]"
  end

  test "the service worker keeps the offline page and clears the saved pages when an account signs in or out" do
    get pwa_service_worker_path(format: :js)

    assert_response :success
    assert_includes response.body, %(const OFFLINE_URL = "#{offline_path}")
    assert_includes response.body, %(url.pathname === "/session")
    assert_includes response.body, "X-Fsy-Offline"
  end

  test "during the week the counselor's three figures speak of tonight, and the charts stay below" do
    get dashboard_path

    assert_select "[data-simple-kpi=Conteo]", text: /Pendiente.*Conteo.*Esta noche/m
    assert_select "a[data-simple-kpi=Conteo][href=?]", company_night_attendance_path(@company, genero: "H", volver: dashboard_path)
    assert_select "[data-simple-kpi=Enfermería]", text: /0.*Enfermería/m
    assert_includes response.body, "Jóvenes por estaca", "las gráficas siguen, después de las cifras"
    assert_select "[data-now-next] a[data-now-agenda][href=?]", agenda_path, false

    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "ausente", absence_reason: "enfermeria" } } }
    InfirmaryVisit.announce(@juan, by: @counselor, reason: "fiebre").start
    get dashboard_path

    assert_select "[data-simple-kpi=Conteo]", text: /21:00.*Enviado.*1 ausente/m
    assert_select "[data-simple-kpi=Enfermería]", text: /1.*Enfermería.*1 en camino/m, message: "cuenta también a los que van en camino"
  end

  test "«Ver agenda» lives inside «Después»" do
    Activity.create!(title: "Cena", category: :comida, date: "2027-01-12", start_time: "21:30", end_time: "22:00")
    Activity.create!(title: "Devocional", category: :comida, date: "2027-01-12", start_time: "22:00", end_time: "22:30")
    get dashboard_path

    assert_select "[data-now] a[href=?]", agenda_path, 1
    assert_select "[data-now-next] a[data-now-agenda][href=?]", agenda_path
  end

  test "an auxiliar with no list to take and coordination keep last night's Conteo figure" do
    auxiliar = person("Aux", "auxiliar", "H")
    @branch.memberships.create!(participant: auxiliar)
    sign_in_as account(auxiliar)
    get dashboard_path
    assert_select "[data-simple-kpi=Conteo]", text: /Sin pasar/

    sign_in_as account(person("Coord", "coordinador", "M"))
    get dashboard_path
    assert_select "[data-simple-kpi=Conteo]", text: /Sin pasar/
  end

  test "the counselor sees today's birthdays of their own jóvenes and the recent notices, before the charts" do
    @juan.update!(birth_date: Date.new(2010, 1, 12))
    outsider = person("Ajeno", "joven", "H").tap { |joven| joven.update!(birth_date: Date.new(2011, 1, 12)) }
    Alert.create!(title: "Cambio de salón", body: "La clase pasa al salón B\nGracias", sender_name: "Dirección", priority: :importante, source: :manual)
    Alert.create!(title: "Vieja", body: "Ya pasó", sender_name: "Dirección", source: :manual, created_at: 2.days.ago)
    Alert.create!(title: "Termina la cena", body: "Sigue el devocional", sender_name: "Agenda", source: :recordatorio)
    get dashboard_path

    assert_select "[data-birthdays] a[data-birthday]", 1
    assert_select "[data-birthdays] a[data-birthday='#{@juan.id}']", text: /#{@juan.full_name}.*Cumple 17 años/m
    assert_select "[data-birthday='#{outsider.id}']", false, "solo los de su compañía"
    assert_select "[data-notices] a[data-notice]", 1
    assert_select "[data-notices]", text: /Cambio de salón.*La clase pasa al salón B.*Importante.*Hoy 21:00.*Dirección/m
    assert_operator response.body.index("data-today"), :<, response.body.index("Jóvenes por estaca"), "las gráficas quedan después"
  end

  test "coordination sees every birthday of the event, jóvenes and staff, but no notices" do
    @juan.update!(birth_date: Date.new(2010, 1, 12))
    staff = person("Lucía", "logistica", "M").tap { |member| member.update!(birth_date: Date.new(1990, 1, 12)) }
    Alert.create!(title: "Cambio de salón", body: "Salón B", sender_name: "Dirección", source: :manual)
    sign_in_as account(person("Coord", "coordinador", "M"))
    get dashboard_path

    assert_select "[data-birthday='#{@juan.id}']"
    assert_select "[data-birthday='#{staff.id}']", text: /Logística.*Cumple 37 años/m
    assert_select "[data-notices]", false
  end

  test "outside the event week, or with nothing to say, the cards stay away" do
    @juan.update!(birth_date: Date.new(2010, 1, 12))
    get dashboard_path(nada: 1)
    assert_select "[data-today]"

    @juan.update!(birth_date: Date.new(2010, 3, 1))
    get dashboard_path
    assert_select "[data-today]", false

    travel_to Time.zone.local(2026, 12, 21, 10)
    @juan.update!(birth_date: Date.new(2010, 12, 21))
    get dashboard_path
    assert_select "[data-today]", false
  end

  test "the agenda folds its legend and lets the browser mark what is on now" do
    activity = Activity.create!(title: "Devocional", category: :comida, date: "2027-01-12", start_time: "20:30", end_time: "21:30")
    get agenda_path(view: "dia", date: "2027-01-12")

    assert_select "details[data-agenda-legend]:not([open]) summary", text: /Tipos de actividad/
    assert_select "[data-controller~=agenda-now][data-agenda-now-scroll-value=true]"
    assert_select "button[data-activity-id='#{activity.id}'][data-starts-at='#{activity.starts_at.iso8601}'][data-ends-at='#{activity.ends_at.iso8601}']" do
      assert_select "[data-agenda-now-badge][hidden]", text: /Ahora/
    end

    get agenda_path(view: "dia", date: "2027-01-12", activity_id: activity.id)
    assert_select "[data-controller~=agenda-now][data-agenda-now-scroll-value=false]", 1, "si pidió una actividad, no se mueve"
  end

  private
    def person(name, rol, gender, company: nil)
      Participant.create!(first_name: name, last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, company: company)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@fsy.com", password: "Prueba123!", participant: participant)
    end
end
