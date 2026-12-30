require "application_system_test_case"

class AgendaCalendarTest < ApplicationSystemTestCase
  setup do
    first = Activity.event_days.first
    @sunday, @saturday = [ first, Activity.event_days.last ].map do |day|
      Activity.create!(title: "Actividad del #{day.day}", category: :actividad, date: day.to_s, start_time: "10:00", end_time: "11:30")
    end
    sign_in_as(users(:one))
    page.current_window.resize_to(1440, 900)
  end

  test "the detail floats beside the activity without covering it, and changes with another one" do
    visit agenda_path(view: "semana")
    [ @sunday, @saturday ].each do |activity|
      find("a[data-activity-id='#{activity.id}']").click
      assert_selector "[data-agenda-sheet-dialog][open] h2", text: activity.title
      assert_selector "[data-agenda-sheet-dialog][open] a", text: "Editar"
      sleep 0.3
      card, block = find("[data-agenda-sheet-dialog]").rect, find("a[data-activity-id='#{activity.id}']").rect
      assert card.x >= block.x + block.width || card.x + card.width <= block.x, "la tarjeta tapa la actividad"
      assert_operator card.x + card.width, :<=, 1440
      tail = find("[data-agenda-tail]").rect
      assert_includes block.y..(block.y + block.height), tail.y + tail.height / 2, "la punta no señala la actividad"
      assert_equal block.x < card.x, tail.x < card.x
    end

    find("[data-agenda-stage-title]").click
    assert_no_selector "[data-agenda-sheet-dialog][open]"
  end

  test "the card grows little by little from the skeleton to the detail, without jumping" do
    @sunday.update!(description: "Un párrafo largo del detalle. " * 30)
    visit agenda_path(view: "semana")
    page.execute_script(<<~JS)
      window.growths = [];
      const panel = document.querySelector('[data-agenda-sheet-target="panel"]');
      const animate = panel.animate.bind(panel);
      panel.animate = (frames, options) => {
        window.growths.push(frames.map((frame) => parseFloat(frame.height)));
        return animate(frames, options);
      };
      document.addEventListener('turbo:frame-load', () => { window.growthsBeforeLoad ??= window.growths.length; }, true);
    JS
    find("a[data-activity-id='#{@sunday.id}']").click
    assert_selector "[data-agenda-sheet-dialog][open] a", text: "Editar"
    sleep 0.6
    assert_equal 1, page.evaluate_script("window.growthsBeforeLoad"), "el detalle se pintó entero antes de empezar a crecer"
    from, to = page.evaluate_script("window.growths").first
    assert_operator to, :>, from + 80
    assert_in_delta to, find("[data-agenda-sheet-target='panel']").rect.height, 1

    find("a[data-activity-id='#{@saturday.id}']").click
    assert_no_text "Un párrafo largo del detalle."
    sleep 0.6
    assert_in_delta to, page.evaluate_script("window.growths").last.first, 1, "al cambiar de actividad parte del tamaño que ya tenía"
  end

  test "full screen covers the menu, survives changing the view, and Esc closes the card first" do
    visit agenda_path(view: "semana")
    click_button "Pantalla completa"
    assert_equal [ 0, 1440 ], stage_box
    find("[data-agenda-view='dia']").click
    assert_text "actividad este día"
    assert_selector ".agenda-stage[data-fullscreen]"

    find("[data-agenda-view='semana']").click
    assert_text "días del evento"
    find("a[data-activity-id='#{@sunday.id}']").click
    assert_selector "[data-agenda-sheet-dialog][open]"
    find("body").send_keys(:escape)
    assert_no_selector "[data-agenda-sheet-dialog][open]"
    assert_selector ".agenda-stage[data-fullscreen]"
    find("body").send_keys(:escape)
    assert_no_selector ".agenda-stage[data-fullscreen]"
    assert_button "Pantalla completa"
  end

  test "the tail follows its activity while scrolling and hides once it is out of view" do
    late = Activity.create!(title: "Fogata", category: :especial, date: @sunday.day.to_s, start_time: "20:00", end_time: "22:00")
    visit agenda_path(view: "semana")
    find("a[data-activity-id='#{late.id}']").click
    assert_selector "[data-agenda-sheet-dialog][open] [data-agenda-tail]"
    page.execute_script("document.querySelector('[data-agenda-scroller]').scrollTop = 0")
    assert_no_selector "[data-agenda-tail]"
    assert_selector "[data-agenda-sheet-dialog][open] h2", text: "Fogata"
  end

  def stage_box
    page.evaluate_script("(() => { const r = document.querySelector('.agenda-stage').getBoundingClientRect(); return [Math.round(r.left), Math.round(r.width)] })()")
  end
end
