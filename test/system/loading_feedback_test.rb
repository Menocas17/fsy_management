require "application_system_test_case"

class LoadingFeedbackTest < ApplicationSystemTestCase
  test "a quick page shows nothing; a slow one shows the loading circle until it renders" do
    sign_in_as(users(:one))
    indicator = "[data-page-loading-indicator]"

    execute_script("document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { action: 'advance' } }))")
    assert_equal false, evaluate_script("'pageLoading' in document.documentElement.dataset"), "nothing before 400 ms"
    assert_selector "html[data-page-loading] #{indicator}", visible: :all

    execute_script("document.dispatchEvent(new CustomEvent('turbo:before-render'))")
    assert_no_selector "html[data-page-loading]", visible: :all
  end

  test "going back paints the saved copy at once, without the loading circle" do
    sign_in_as(users(:one))

    execute_script("document.dispatchEvent(new CustomEvent('turbo:visit', { detail: { action: 'restore' } }))")
    sleep 0.6
    assert_no_selector "html[data-page-loading]", visible: :all
  end

  test "Turbo's progress bar stays hidden" do
    sign_in_as(users(:one))
    execute_script("const bar = document.createElement('div'); bar.className = 'turbo-progress-bar'; document.body.append(bar)")

    assert_equal "none", evaluate_script("getComputedStyle(document.querySelector('.turbo-progress-bar')).display")
  end

  test "ordering the rooms tells what it's doing instead of the loading circle, and so does applying it" do
    Hallway.create!(name: "A", new_rooms: "01-06", new_rooms_capacity: 4)
    sign_in_as(users(:one))
    visit rooms_path

    slow_room_planner do
      find("[data-rooms-action='ordenar']").click
      assert_room_plan_loading "Buscando el mejor acomodo"
      assert_selector "[data-rooms-action='reordenar']"
      assert_no_selector "html[data-page-loading]", visible: :all

      find("[data-rooms-action='reordenar']").click
      assert_room_plan_loading "Buscando el mejor acomodo"
      assert_no_selector "html[data-page-loading]", visible: :all

      find("[data-rooms-action='aplicar']").click
      click_on "Sí, aplicar"
      assert_room_plan_loading "Aplicando la distribución"
      assert_current_path rooms_path
      assert_no_selector "html[data-page-loading]", visible: :all
    end
  end

  test "touching a bottom bar option starts its visit before the finger lifts, except during the tutorial" do
    sign_in_as(users(:one))
    touch = <<~JS
      document.querySelector('a[data-bottom-nav-item="Agenda"]').dispatchEvent(
        new PointerEvent('pointerdown', { pointerType: 'touch', isPrimary: true, bubbles: true }))
    JS

    execute_script("sessionStorage.setItem('fsy:tour', '{}')")
    execute_script(touch)
    sleep 0.5
    assert_current_path dashboard_path

    execute_script("sessionStorage.removeItem('fsy:tour')")
    execute_script(touch)
    assert_current_path agenda_path
    assert_selector "a[data-bottom-nav-item='Agenda'][data-turbo-prefetch='false']", visible: :all
  end

  private
    def assert_room_plan_loading(title)
      assert_selector "[data-room-plan-loading]", text: title
      assert_equal "0", evaluate_script("getComputedStyle(document.querySelector('[data-page-loading-indicator]')).opacity")
    end

    def slow_room_planner
      original = RoomPlanner.method(:new)
      RoomPlanner.define_singleton_method(:new) { |**options| sleep 1.5; original.call(**options) }
      yield
    ensure
      RoomPlanner.singleton_class.remove_method(:new)
    end
end
