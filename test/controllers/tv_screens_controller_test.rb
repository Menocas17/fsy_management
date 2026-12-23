require "test_helper"

class TvScreensControllerTest < ActionDispatch::IntegrationTest
  setup do
    @token = TvScreen.regenerate!
  end

  test "the secret link opens the screen without signing in" do
    travel_to Time.zone.local(2027, 1, 12, 10, 20) do
      Activity.create!(title: "Vivir el Evangelio", category: "clase", starts_at: Time.zone.local(2027, 1, 12, 10, 0),
                       ends_at: Time.zone.local(2027, 1, 12, 11, 0), location: "Salón principal")
      Activity.create!(title: "Almuerzo", category: "comida", starts_at: Time.zone.local(2027, 1, 12, 12, 0),
                       ends_at: Time.zone.local(2027, 1, 12, 13, 0))

      get tv_screen_path(@token)

      assert_response :success
      assert_select ".tv-now h2", "Vivir el Evangelio"
      assert_select ".tv-bar-labels", /Faltan 40 min/
      assert_select ".tv-next .tv-item", text: /Almuerzo/
      assert_select ".tv-day li.tv-current", text: /Vivir el Evangelio/
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_equal "no-referrer", response.headers["Referrer-Policy"]
    end
  end

  test "a wrong, missing or old link answers not found" do
    get tv_screen_path("otro")
    assert_response :not_found

    old = @token
    TvScreen.regenerate!
    get tv_screen_path(old)
    assert_response :not_found

    AppSetting.where(key: TvScreen::KEY).delete_all
    get tv_screen_path(old)
    assert_response :not_found
  end

  test "while the arrival registro is open it shows how many jóvenes arrived, without names" do
    ScanWindow.activate!(ScanWindow.arrival)
    Checkin.register(participant: participants(:juan), recorded_by: nil)

    get tv_screen_path(@token)

    assert_select "[data-tv-registro]"
    assert_select ".tv-donut-center b", "100%"
    assert_select ".tv-stake", text: %r{Bello Horizonte\s*1 / 1}
    assert_not_includes response.body, "Juan"
    assert_not_includes response.body, "Pérez"
  end

  test "the refresh brings only the board" do
    get tv_screen_path(@token, tablero: 1)

    assert_response :success
    assert_select "main.tv-main"
    assert_select "header", false
  end

  test "before the event it counts down to the staff's first day" do
    travel_to Time.zone.local(2027, 1, 7, 9, 0) do
      get tv_screen_path(@token)

      assert_select ".tv-now h2", "Faltan 3 días"
    end
  end
end
