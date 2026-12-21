require "test_helper"

# Durante el evento: el modo sin conexión (la página «Sin conexión», lo que guarda cada teléfono y el service
# worker), el inicio de consejeros y auxiliares en la semana, y la agenda con «Ahora».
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

  # ---------- Sin conexión ----------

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
    assert_equal [ "agenda", "qr", "conteo-#{@company.id}-H" ], pages.pluck("key")
    assert_equal participant_qr_path(@counselor), pages.second["url"]
    assert_equal company_night_attendance_path(@company, genero: "H"), pages.third["url"]
    assert_equal "Conteo · Compañía 3 · hombres", pages.third["label"]
  end

  test "whoever takes no list saves only the agenda and the QR" do
    sign_in_as account(person("Dir", "director", "M"))
    get offline_pages_path, as: :json

    assert_equal %w[agenda qr], response.parsed_body["pages"].pluck("key")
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

  # ---------- El inicio en la semana ----------

  test "during the week a counselor's home shows tonight's Conteo and their jóvenes in the infirmary instead of the charts" do
    get dashboard_path

    assert_select "[data-tonight-list='#{@company.id}-H']", text: /Compañía 3.*Hombres · .*Pendiente/m do
      assert_select "a[href=?]", company_night_attendance_path(@company, genero: "H", volver: dashboard_path), text: "Pasar lista"
    end
    assert_select "[data-tonight-infirmary-empty]", text: /Ninguno de tus jóvenes/
    refute_includes response.body, "Jóvenes por estaca"

    patch company_night_attendance_path(@company, genero: "H"), params: { marks: { @juan.id => { status: "ausente", absence_reason: "enfermeria" } } }
    InfirmaryVisit.announce(@juan, by: @counselor, reason: "fiebre").start
    get dashboard_path

    assert_select "[data-tonight-list='#{@company.id}-H']", text: /Hombres · .*Enviado a las 21:00 · 1 ausente.*Ver lista/m
    assert_select "[data-tonight-visit]", { count: 1, text: /Juan.*Desde las 21:00 · Fiebre.*En camino/m }
  end

  test "with the jóvenes still closed a counselor keeps the usual home, without names of jóvenes" do
    InfirmaryVisit.announce(@juan, by: @counselor, reason: "fiebre").start
    CompanyReveal.close_jovenes!
    get dashboard_path

    assert_select "[data-now]", 1
    assert_select "[data-tonight]", 0
    refute_includes response.body, @juan.full_name
  end

  test "an auxiliar whose branch has every counselor gets no list to take, and coordination keeps the charts" do
    auxiliar = person("Aux", "auxiliar", "H")
    @branch.memberships.create!(participant: auxiliar)
    sign_in_as account(auxiliar)
    get dashboard_path

    assert_select "[data-tonight-conteo]", text: /no te toca pasar lista/
    assert_select "[data-tonight-conteo] a[href=?]", night_attendances_path, text: "Ver el Conteo"

    sign_in_as account(person("Coord", "coordinador", "M"))
    get dashboard_path
    assert_select "[data-tonight]", 0
    assert_includes response.body, "Jóvenes por estaca"
  end

  # ---------- La agenda ----------

  test "the agenda folds its legend and lets the browser mark what is on now" do
    activity = Activity.create!(title: "Devocional", category: :comida, date: "2027-01-12", start_time: "20:30", end_time: "21:30")
    get agenda_path(view: "dia", date: "2027-01-12")

    assert_select "details[data-agenda-legend]:not([open]) summary", text: /Tipos de actividad/
    assert_select "[data-controller=agenda-now][data-agenda-now-scroll-value=true]"
    assert_select "details[data-activity-id='#{activity.id}'][data-starts-at='#{activity.starts_at.iso8601}'][data-ends-at='#{activity.ends_at.iso8601}']" do
      assert_select "[data-agenda-now-badge][hidden]", text: /Ahora/
    end

    get agenda_path(view: "dia", date: "2027-01-12", activity_id: activity.id)
    assert_select "[data-controller=agenda-now][data-agenda-now-scroll-value=false]", 1, "si pidió una actividad, no se mueve"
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
