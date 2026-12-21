require "application_system_test_case"

# El mapa del hotel (room_maps/show, hotel_map_controller): tocar un cuarto abre su detalle, la búsqueda lleva al
# cuarto de una persona con el punto verde, y en el teléfono el detalle es una hoja que no tapa el mapa entero.
class HotelMapTest < ApplicationSystemTestCase
  setup do
    @admin = users(:one)
    Hallway.load_layout!
    company = Company.create!(number: 4)
    @girls = %w[Ana Berta Carla].map { |name| person(name, "M", company: company, room: "018") }
    @boy = person("Pedro", "H", company: company, room: "020")
    person("Pablo", "H", company: company, room: "020")
  end

  teardown do
    cdp("Emulation.clearDeviceMetricsOverride")
    cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "tapping a room shows who sleeps there and searching someone marks their room" do
    sign_in_as(@admin)
    visit room_map_path

    assert_selector "[data-room='018'][data-state='M']"
    assert_selector "[data-room='020'][data-state='H']"
    assert_selector "[data-room='164'][data-state='empty']"
    shot("escritorio")

    find("[data-room='018']").click
    within("[data-map-detail='018']") do
      assert_text "Pasillo A1"
      assert_selector "[data-map-occupants] li", count: 3
    end
    assert_includes current_url, "cuarto=018"

    find("[data-hotel-map-target='search']").fill_in(with: "Pedro")
    within("[data-map-results]") { click_on "Pedro" }
    assert_selector "[data-map-detail='020'] [data-map-occupant]", text: /Duerme aquí/
    assert_selector "[data-hotel-map-target='pin']:not([hidden])", visible: :all
    shot("escritorio-busqueda")

    click_on "Por compañía"
    assert_selector "[data-hotel-map-target='viewport'][data-mode='compania']"
    shot("escritorio-companias")
  end

  test "the profile opens the map on the person's room, and on a phone the detail is a sheet" do
    sign_in_as(@admin)
    emulate_phone(390)
    visit participant_path(@girls.first)
    click_on "018"

    assert_current_path room_map_path(cuarto: "018", persona: @girls.first.id)
    assert_selector "[data-hotel-map-target='stage'][data-fullscreen]", visible: :all
    assert_selector "[data-hotel-map-target='panel'][data-open]"
    assert_selector "[data-map-occupant]", text: /Duerme aquí/
    sleep 0.5
    shot("telefono-ficha")
    assert_equal evaluate_script("window.innerWidth"), evaluate_script("document.documentElement.scrollWidth")

    find("[data-hotel-map-target='panel'] button[aria-label='Cerrar']").click
    assert_no_selector "[data-hotel-map-target='panel'][data-open]"
    visit room_map_path
    sleep 0.3
    shot("telefono-inicio")
    find("button[aria-label='Salir de pantalla completa']").click
    assert_no_selector "[data-hotel-map-target='stage'][data-fullscreen]"
    shot("telefono-minimizado")
    find("[data-map-expand]").click
    assert_selector "[data-hotel-map-target='stage'][data-fullscreen]"
    find("[data-hotel-map-controls] button[aria-label='Ver todos los cuartos']").click
    sleep 0.5
    shot("telefono-todo")

    visit room_map_path(plano: "foto", cuarto: "018")
    assert_selector "[data-hotel-map-target='viewport'][data-plano='foto']"
    assert_selector "[data-hotel-map-target='panel'][data-open]"
    sleep 0.5
    shot("telefono-foto-cuarto")
    find("[data-hotel-map-target='panel'] button[aria-label='Cerrar']").click
    visit room_map_path(plano: "foto")
    sleep 0.5
    shot("telefono-foto")
  end

  private
    def person(name, gender, company:, room:)
      Participant.create!(first_name: name, last_name: "Prueba", age: 15, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", rol: "joven", gender: gender, company: company, room: room)
    end

    def emulate_phone(width)
      cdp("Emulation.setDeviceMetricsOverride", width: width, height: 844, deviceScaleFactor: 2, mobile: true)
      cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    end

    # MAP_SHOTS=<carpeta> guarda capturas para revisar el diseño a ojo; sin ella, nada.
    def shot(name)
      return if ENV["MAP_SHOTS"].blank?

      page.save_screenshot(File.join(ENV["MAP_SHOTS"], "#{name}.png"))
    end

    def cdp(command, **params)
      page.driver.browser.execute_cdp(command, **params)
    end
end
