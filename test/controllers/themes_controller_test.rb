require "test_helper"

# El tema personal: los colores y el mensaje solo para la cuenta que lo tiene, y el mensaje una sola vez.
class ThemesControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "without a theme nothing changes" do
    sign_in_as(@user)
    get dashboard_path

    assert_select "body.theme-rosa", count: 0
    assert_select "dialog#theme-greeting", count: 0
  end

  test "with the theme the body carries it and the greeting shows once" do
    @user.update!(theme: "rosa")
    sign_in_as(@user)
    get dashboard_path

    assert_select "body.theme-rosa"
    assert_select "dialog#theme-greeting"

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

  test "only known themes are accepted" do
    assert_not @user.update(theme: "verde")
  end
end
