require "application_system_test_case"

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
    shot("escritorio-cuarto")

    find("[data-hotel-map-target='search']").fill_in(with: "Pedro")
    within("[data-map-results]") { click_on "Pedro" }
    assert_selector "[data-map-detail='020'] [data-map-occupant]", text: /Duerme aquí/
    assert_selector "[data-hotel-map-target='pin']:not([hidden])", visible: :all
    shot("escritorio-busqueda")
  end

  test "the room plan is looked over on the map before applying it: rooms, search and a filter that survives reordering" do
    Room.where(number: "017").update_all(purpose: Room.purposes[:fuera_de_uso])
    sign_in_as(@admin)
    reduce_motion
    visit room_plan_path

    find("[data-hotel-map-target='search']").fill_in(with: "bérta")
    find("[data-hotel-map-target='results'] button", text: "Berta").click
    assert_selector "[data-hotel-map-target='panel'][data-open] [data-plan-person]", count: 3
    assert_selector "[data-hotel-map-target='pin']:not([hidden])", visible: :all

    find("[data-room='017']").click
    assert_selector "[data-hotel-map-target='panel']", text: "Está fuera de uso"
    fill_in "Número de compañía", with: "4"
    assert_selector "[data-map-filter-chip]", text: "Compañía 4"

    find("[data-rooms-action='reordenar']").click
    assert_current_path(/semilla=/)
    assert_selector "[data-map-filter-chip]", text: "Compañía 4"
    assert_equal "018", @girls.first.reload.room, "ver la propuesta no guarda nada"

    emulate_phone(360)
    visit room_plan_path
    assert_no_selector "[data-hotel-map-target='stage'][data-fullscreen]"
    assert_equal evaluate_script("window.innerWidth"), evaluate_script("document.documentElement.scrollWidth")
    find("[data-map-expand]").click
    assert_selector "[data-hotel-map-target='stage'][data-fullscreen]"
  end

  test "on a phone, filtering by company or role highlights the rooms and the filter survives a reload" do
    other = Company.create!(number: 9)
    person("Nora", "M", company: other, room: "164")
    sign_in_as(@admin)
    emulate_phone(360)
    visit room_map_path

    find("[data-map-filter-open]").click
    fill_in "Número de compañía", with: "99"
    assert_button "Sin cuartos en el mapa", disabled: true
    fill_in "Número de compañía", with: "4"
    click_on "Ver 2 cuartos"
    assert_no_selector "#map-filters[data-open]", visible: :all
    assert_selector "[data-map-filter-chip]", text: /Compañía 4\s*2 cuartos/
    assert_equal %w[018 020], highlighted_rooms
    assert_includes current_url, "filtro=compania-4"
    assert_equal evaluate_script("window.innerWidth"), evaluate_script("document.documentElement.scrollWidth")

    visit current_url
    assert_selector "[data-map-filter-chip]", text: "Compañía 4"
    assert_equal %w[018 020], highlighted_rooms

    find("[data-map-filter-open]").click
    select "Joven", from: "Filtrar por rol"
    assert_equal "", find_field("Número de compañía").value
    click_on "Ver 3 cuartos"
    assert_selector "[data-map-filter-chip]", text: /Joven\s*3 cuartos/
    assert_equal %w[018 020 164], highlighted_rooms

    click_on "Quitar filtro"
    assert_no_selector "[data-map-filter-chip]"
    assert_empty highlighted_rooms
    assert_not_includes current_url, "filtro="
  end

  test "on a phone, the legend opens whole from its button and closes when the map is tapped" do
    Room.where(number: "017").update_all(purpose: Room.purposes[:fuera_de_uso])
    person("Rita", "M", company: nil, room: "019").update_columns(rol: Participant.rols[:consejero])
    sign_in_as(@admin)
    emulate_phone(320)
    visit room_map_path

    assert_no_selector "[data-map-legend-state]"
    click_on "Leyenda"
    assert_selector "[data-map-legend-state='off']", text: "Fuera de uso"
    assert_selector "[data-map-legend-symbol='shield-user']", text: "Consejeros"
    assert evaluate_script("document.querySelector('#map-legend').getBoundingClientRect().right <= window.innerWidth")
    shot("telefono-leyenda")

    find("[data-room='061']").click
    assert_no_selector "[data-map-legend-state]"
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
  end

  test "on a phone, dragging down halfway through the occupants scrolls them instead of closing the sheet" do
    person("Diana", "M", company: @girls.first.company, room: "018")
    sign_in_as(@admin)
    emulate_phone(390, height: 600)
    visit room_map_path(cuarto: "018")

    assert_selector "[data-map-room-actions]"
    sleep 0.5
    assert evaluate_script("document.querySelector('[data-map-room-actions]').getBoundingClientRect().bottom <= window.innerHeight")

    drag_occupants_down(scrolled: 60)
    assert_selector "[data-hotel-map-target='panel'][data-open]"

    drag_occupants_down(scrolled: 0)
    assert_no_selector "[data-hotel-map-target='panel'][data-open]"
  end

  test "a held bed is given to someone of the staff from the room's detail, on a computer and on a phone" do
    room = Room.find_by!(number: "020")
    room.update!(capacity: 4)
    first, second = [ "Marcos por confirmar", "Tomás por confirmar" ].map { |name| room.bed_holds.create!(name: name, note: "Logística", gender: "H") }
    marcos, tomas = %w[Marcos Tomás].map { |name| person(name, "H", company: nil, room: nil, rol: "logistica") }
    tomas.update!(room: "164")
    sign_in_as(@admin)
    reduce_motion

    visit room_map_path(cuarto: "020")
    shot("dar-escritorio-cerrado")
    give_bed(first, marcos, "dar-escritorio")
    assert_selector "[data-map-detail='020'] [data-map-occupants] li", text: "Marcos Prueba"
    assert_selector "[data-bed-hold]", count: 1
    shot("dar-escritorio-listo")

    emulate_phone(390)
    visit rooms_path
    assert_equal evaluate_script("window.innerWidth"), evaluate_script("document.documentElement.scrollWidth")
    find("[data-free-room='018']").click
    assert_current_path room_map_path(cuarto: "018")
    visit room_map_path(cuarto: "020")
    shot("dar-telefono-cerrado")
    give_bed(second, tomas, "dar-telefono")
    assert_selector "[data-map-detail='020'] [data-map-occupants] li", text: "Tomás Prueba"
    assert_no_selector "[data-bed-hold]"
    shot("dar-telefono-listo")
    assert_equal %w[020 020], [ marcos, tomas ].map { |member| member.reload.room }
  end

  private
    def give_bed(hold, member, name)
      within("[data-bed-hold='#{hold.id}']") do
        find("summary").click
        assert_button "Darle la cama"
        sleep 0.3
        assert evaluate_script("document.querySelector('[data-bed-hold=\"#{hold.id}\"] form').getBoundingClientRect().bottom <= document.querySelector('[data-map-detail-scroll]').getBoundingClientRect().bottom"),
               "el formulario queda tapado al abrirlo"
        shot("#{name}-abierto")
        find("select").click
      end
      within("dialog[data-controller~='select-sheet']") do
        assert_text member.full_name
        shot("#{name}-lista")
        find("li button", text: member.full_name).click
      end
      click_on "Darle la cama"
      assert_text "#{member.full_name} ya está en el cuarto 020."
      assert_current_path room_map_path(cuarto: "020")
    end

    def highlighted_rooms
      evaluate_script("[...document.querySelectorAll('.hotel-map-room.is-match')].map((room) => room.dataset.room).sort()")
    end

    def drag_occupants_down(scrolled:)
      reached = evaluate_script(<<~JS)
        (() => {
          const scroller = document.querySelector('[data-map-detail-scroll]');
          scroller.scrollTop = #{scrolled};
          const target = scroller.querySelector('li');
          const fire = (type, y) => {
            const touch = new Touch({ identifier: 1, target, clientX: 200, clientY: y });
            const touches = type === 'touchend' ? [] : [touch];
            target.dispatchEvent(new TouchEvent(type, { touches, changedTouches: [touch], bubbles: true, cancelable: true }));
          };
          fire('touchstart', 300);
          for (let y = 310; y <= 560; y += 10) fire('touchmove', y);
          fire('touchend', 560);
          return scroller.scrollTop;
        })()
      JS
      assert_equal scrolled, reached
      sleep 0.5
    end

    def person(name, gender, company:, room:, rol: "joven")
      Participant.create!(first_name: name, last_name: "Prueba", age: 15, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", rol: rol, gender: gender, company: company, room: room)
    end

    def emulate_phone(width, height: 844)
      cdp("Emulation.setDeviceMetricsOverride", width: width, height: height, deviceScaleFactor: 2, mobile: true)
      cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    end

    # MAP_SHOTS=<carpeta> guarda capturas para revisar el diseño a ojo.
    def shot(name)
      return if ENV["MAP_SHOTS"].blank?

      page.save_screenshot(File.join(ENV["MAP_SHOTS"], "#{name}.png"))
    end

    def cdp(command, **params)
      page.driver.browser.execute_cdp(command, **params)
    end
end
