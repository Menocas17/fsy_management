require "test_helper"

# El tema personal: los colores y el mensaje solo para la cuenta que lo tiene, y el mensaje una sola vez.
class ThemesControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "without a theme nothing changes" do
    sign_in_as(@user)
    get dashboard_path

    assert_select "html[data-personal-theme]", count: 0
    assert_select "body.theme-rosa", count: 0
    assert_select "dialog#theme-greeting", count: 0
  end

  test "with the theme the body carries it and the greeting shows once" do
    @user.update!(theme: "rosa")
    sign_in_as(@user)
    get dashboard_path

    assert_select "html[data-personal-theme='rosa']"
    assert_select "body.theme-rosa"
    assert_select "dialog#theme-greeting[data-controller='theme-greeting']"

    patch theme_path, params: { keep: "1" }
    assert_equal "rosa", @user.reload.theme
    assert_not_nil @user.theme_greeted_at

    get dashboard_path
    assert_select "body.theme-rosa"
    assert_select "dialog#theme-greeting", count: 0
  end

  test "declining drops the theme" do
    @user.update!(theme: "rosa")
    sign_in_as(@user)

    patch theme_path, params: { keep: "0" }

    assert_nil @user.reload.theme
    assert_not_nil @user.theme_greeted_at
  end

  test "keeping it from the dialog closes it and drops the petals without reloading" do
    @user.update!(theme: "rosa")
    sign_in_as(@user)

    patch theme_path, params: { keep: "1" }, as: :turbo_stream

    assert_response :success
    assert_match %(action="remove" target="theme-greeting"), response.body
    assert_match %(class="petals"), response.body
  end

  test "the flower sits on the top bar photo and next to the name only with the theme" do
    sign_in_as(@user)
    get dashboard_path
    assert_select "span.text-ink-900 svg.text-primary-500", count: 0
    assert_select "span.relative > span.text-primary-500 svg", count: 0

    @user.update!(theme: "rosa", theme_greeted_at: Time.current)
    get dashboard_path
    assert_select "span.text-ink-900 svg.text-primary-500"
    assert_select "span.relative > span.text-primary-500 svg"
  end

  test "only known themes are accepted" do
    assert_not @user.update(theme: "verde")
  end
end
