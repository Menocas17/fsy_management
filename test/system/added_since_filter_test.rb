require "application_system_test_case"

class AddedSinceFilterTest < ApplicationSystemTestCase
  setup do
    @recent, @old = [ [ "Ana", 1.day.ago ], [ "Delia", 40.days.ago ] ].map do |name, at|
      Participant.create!(first_name: name, last_name: "Agregada", age: 15, stake: "las_americas", shirt_number: "m",
                          gender: "M", rol: :joven, created_at: at)
    end
    sign_in_as users(:one)
  end

  test "choosing «Desde una fecha» asks for the date and then filters" do
    visit participants_path
    assert_text @old.full_name
    assert_no_field "desde"

    choose_added "Desde una fecha…"
    assert_field "desde"
    assert_text @old.full_name

    fill_in "desde", with: 3.days.ago.strftime("%d/%m/%Y")
    find_field("desde").send_keys(:tab)
    assert_no_text @old.full_name
    assert_text @recent.full_name

    choose_added "Últimos 30 días"
    assert_no_field "desde"
    assert_selector "[data-active-filter='agregados']", text: "Agregados en los últimos 30 días"
    assert_no_current_path(/desde=/, url: true)
  end

  private
    def choose_added(label)
      find("select[name='agregados']").evaluate_script(<<~JS, label)
        (() => { const option = [...this.options].find((o) => o.text === arguments[0]); this.value = option.value;
                 this.dispatchEvent(new Event('change', { bubbles: true })); return true; })()
      JS
    end
end
