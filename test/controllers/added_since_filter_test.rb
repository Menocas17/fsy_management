require "test_helper"

class AddedSinceFilterTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:one))
    @today = add_joven("Ana", Time.current)
    @week = add_joven("Berta", 7.days.ago.beginning_of_day)
    @month = add_joven("Carla", 8.days.ago)
    @old = add_joven("Delia", 40.days.ago)
  end

  test "the jóvenes list shows who was added lately, newest first" do
    { "hoy" => [ @today ], "7" => [ @today, @week ], "30" => [ @today, @week, @month ] }.each do |key, expected|
      get participants_path(agregados: key)
      assert_listed expected, key
      assert_select "[data-active-filter='agregados']"
    end

    get participants_path(agregados: "7")
    assert_operator response.body.index(@today.full_name), :<, response.body.index(@week.full_name)
    assert_includes response.body, "Agregado el #{@week.created_at.strftime('%d/%m/%Y')}"
  end

  test "from a chosen date, and removing the filter also drops the date" do
    from = 8.days.ago.strftime("%d/%m/%Y")
    get participants_path(agregados: "fecha", desde: from, gender: "M")

    assert_listed [ @today, @week, @month ], "fecha"
    assert_select "input[name='desde'][value='#{from}']:not([disabled])"
    assert_select "[data-active-filter='agregados'][href='#{participants_path(gender: 'M')}']", text: /Agregados desde el #{from}/
  end

  test "a missing, impossible or unknown value filters nothing" do
    [ { agregados: "fecha" }, { agregados: "fecha", desde: "31/02/2026" }, { agregados: "otro" }, { agregados: { a: "7" } } ].each do |query|
      get participants_path(query)
      assert_response :success
      assert_listed [ @today, @week, @month, @old ], query.to_s
      assert_select "[data-active-filter='agregados']", false
    end
  end

  test "the printed list follows the filter and the staff list does not offer it" do
    get participants_path(agregados: "7", format: :pdf)
    assert_equal "application/pdf", response.media_type

    get staff_participants_path(agregados: "7")
    assert_select "select[name='agregados']", false
    assert_select "[data-active-filter='agregados']", false
  end

  private
    def add_joven(name, at)
      Participant.create!(first_name: name, last_name: "Agregada", age: 15, stake: "las_americas", shirt_number: "m",
                          gender: "M", rol: :joven, created_at: at)
    end

    def assert_listed(expected, label)
      [ @today, @week, @month, @old ].each do |joven|
        assert_equal expected.include?(joven), response.body.include?(joven.full_name), "#{label}: #{joven.first_name}"
      end
    end
end
