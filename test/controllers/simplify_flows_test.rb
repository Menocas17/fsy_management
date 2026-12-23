require "test_helper"

# Simplificar flujos: el aviso médico solo para lo crítico, la cuenta regresiva hasta el día del staff con un solo
# cálculo, y «Más» en grupos.
class SimplifyFlowsTest < ActionDispatch::IntegrationTest
  setup do
    @director = Participant.create!(first_name: "Dir", last_name: "Prueba", age: 40, stake: "bello_horizonte", ward: "la_rotonda",
                                    shirt_number: "m", gender: "H", rol: "director")
    @user = User.create!(email_address: "dir@fsy.com", password: "Prueba123!", participant: @director)
    sign_in_as @user
  end

  test "the profile flags only what is critical, naming it" do
    juan = participants(:juan)
    juan.update!(medical_information: "Vitaminas diarias", diet: "Vegetariano")
    get participant_path(juan)
    assert_select "[data-medical-alert]", false
    assert_includes response.body, "Vitaminas diarias", "sigue a la vista como un dato más"

    juan.update!(medical_information: "Usa inhalador", diet: "Alérgico al maní")
    get participant_path(juan)
    assert_select "[data-medical-alert]", text: /Requiere atención · Alergia y Asma/
  end

  test "the countdown and «Lo que sigue» count to the staff's Sunday with the same number" do
    travel_to Time.zone.local(2026, 12, 21, 14) do
      get dashboard_path
    end

    assert_includes response.body, "Comienza el domingo 10 de enero de 2027"
    assert_select "[data-countdown-starts-at-value=?]", Time.zone.local(2027, 1, 10, 7).iso8601
    assert_select "[data-countdown-target=days]", text: "19"
    assert_select "[data-next-item=event]", text: /Faltan 19 días/
    assert_select "[data-next-item=event]", text: /Faltan 20 días/, count: 0
  end

  test "the last day before it says «Mañana», not «Es hoy»" do
    travel_to Time.zone.local(2027, 1, 9, 10) do
      get dashboard_path
    end
    assert_select "[data-next-item=event]", text: /Mañana/
  end

  test "a joven still counts down to Monday" do
    joven = participants(:juan)
    sign_in_as User.create!(email_address: "juan@fsy.com", password: "Prueba123!", participant: joven)
    travel_to Time.zone.local(2026, 12, 21, 14) do
      get dashboard_path
    end
    assert_select "[data-countdown-starts-at-value=?]", Time.zone.local(2027, 1, 11, 7).iso8601
  end

  test "«Más» comes in groups, each with its color" do
    @user.update!(simple_mode: true)
    get dashboard_path

    assert_equal %w[atajos seguimiento participantes evento logistica], css_select("[data-more-items] [data-more-group]").map { |group| group["data-more-group"] }
    assert_select "[data-more-group=seguimiento] h3", text: "Seguimiento"
    assert_select "[data-more-group=seguimiento] a[data-more-item] span.bg-cat-rose\\/15"
    assert_select "[data-more-group=evento] a[data-more-item] span.bg-cat-indigo\\/15"
  end

  test "the opening plan shows the four steps in order, which one is next and who did each" do
    CompanyReveal.close!
    CompanyReveal.close_to_jovenes!
    get settings_path
    assert_equal %w[companias jovenes arrival finalizar], css_select("[data-opening-step]").map { |step| step["data-opening-step"] }
    assert_select "[data-opening-step=companias][data-opening-state=siguiente]", text: /Siguiente/
    assert_select "[data-opening-progress='0']", text: "0 de 4"

    patch company_reveal_settings_path, params: { abrir: "1" }
    assert_redirected_to settings_path(anchor: "settings-opening")
    patch scan_windows_settings_path, params: { scan: "arrival", volver: settings_path(anchor: "settings-opening") }
    assert_redirected_to settings_path(anchor: "settings-opening")
    assert_equal 1, AuditLog.where(action: "arrival_scan_opened").count, "queda en Historial quién la activó"

    get settings_path
    assert_select "[data-opening-step=companias][data-opening-state=hecho] [data-opening-last]", text: /Hecho: Dir Prueba/
    assert_select "[data-opening-step=jovenes][data-opening-state=siguiente]"
    assert_select "[data-opening-step=arrival][data-opening-state=hecho]", text: /Abierto ahora.*Hecho: Dir Prueba/m
    assert_select "[data-opening-progress='2']"

    patch finish_checkins_path, params: { volver: settings_path(anchor: "settings-opening") }
    assert_redirected_to settings_path(anchor: "settings-opening")
    get settings_path
    assert_select "[data-opening-step=finalizar][data-opening-state=hecho] [data-opening-finish=reabrir]"
  end

  test "whoever only runs the scanner sees the reveal steps without their switches" do
    logistics = Participant.create!(first_name: "Luis", last_name: "Mena", age: 40, stake: "las_americas", shirt_number: "m", gender: "H", rol: :director_logistica)
    sign_in_as User.create!(email_address: "luis@fsy.com", password: "Logistica1!", participant: logistics)
    get settings_path

    assert_select "[data-opening-step=companias] [role=switch]", false
    assert_select "[data-opening-step=arrival] [role=switch]"
    assert_select "[data-opening-step=finalizar] [data-opening-finish=finalizar]"
  end
end
