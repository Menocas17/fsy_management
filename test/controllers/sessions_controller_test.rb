require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "the sign in page takes the event dates from the configuration" do
    config = Rails.configuration.x
    start_on, end_on = config.event_start_on, config.event_end_on
    config.event_start_on, config.event_end_on = Date.new(2028, 1, 9), Date.new(2028, 1, 14)

    get new_session_path
    assert_includes response.body, "9 al 14 de enero de 2028"
    assert_includes response.body, "9 al 14 de enero</p>"
    assert_not_includes response.body, "11 al 16"
  ensure
    config.event_start_on, config.event_end_on = start_on, end_on
  end

  # Entrar cambia de layout: con Turbo el script del tema corría con el nonce de la página de login y la CSP lo frenaba.
  test "signing in leaves the login page with a full load" do
    get new_session_path
    assert_select "form[action='#{session_url}'][data-turbo='false']"
  end

  test "a background JSON request without a session doesn't decide where signing in lands" do
    get agenda_path
    get offline_pages_path, headers: { "Accept" => "application/json" }

    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to agenda_url
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to dashboard_url
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "an account whose ficha is gone cannot sign in, even with the right password" do
    orphan = User.create!(email_address: "huerfano@fsy.com", password: "Password123!")

    post session_path, params: { email_address: orphan.email_address, password: "Password123!" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id]
    assert LoginAttempt.recent.first.result_failed?
  end

  test "an open session of an account that lost its ficha is closed" do
    user = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_in_as(user)
    user.update_column(:participant_id, nil)

    get dashboard_path

    assert_redirected_to new_session_path
    assert_not Session.exists?(user_id: user.id)
  end

  test "a session in daily use still ends after Session::MAX_AGE" do
    sign_in_as(@user)
    Current.session.update_columns(created_at: (Session::MAX_AGE + 1.day).ago, updated_at: 1.minute.ago)

    get dashboard_path
    assert_redirected_to new_session_path
  end

  test "passwords and emails never reach the logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter("email_address" => "a@b.com", "password" => "x", "password_confirmation" => "x", "password_challenge" => "x")

    assert filtered.values.all?("[FILTERED]"), filtered.inspect
  end

  test "a page the service worker saves after signing out does not become where the next sign in lands" do
    get dashboard_path, headers: { "X-Fsy-Warm" => "1" }
    assert_response :unauthorized

    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to dashboard_path
  end

  test "an expired sign in form goes back to a fresh one that works, without touching the account" do
    with_forgery_protection do
      assert_no_difference -> { LoginAttempt.count } do
        post session_path, params: { authenticity_token: "vencido", email_address: @user.email_address, password: "password" }
      end
      assert_redirected_to new_session_path(vencido: 1)

      follow_redirect!
      assert_select "[role=alert]", /había vencido/
      token = css_select("form input[name=authenticity_token]").first["value"]
      post session_path, params: { authenticity_token: token, email_address: @user.email_address, password: "password" }
      assert_redirected_to dashboard_path
    end
  end

  test "without cookies the explanation still shows" do
    with_forgery_protection do
      post session_path, params: { email_address: @user.email_address, password: "password" }
      location = response.location
      reset!

      get location
      assert_select "[role=alert]", /acepte cookies/
    end
  end

  test "a sign out with an expired token is still rejected" do
    sign_in_as(@user)
    with_forgery_protection { delete session_path }

    assert_response :unprocessable_entity
    assert Session.exists?(user_id: @user.id)
  end

  private
    def with_forgery_protection
      previous = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
end
