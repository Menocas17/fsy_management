require "test_helper"

class InstallSheetsControllerTest < ActionDispatch::IntegrationTest
  test "the pages carry only the empty holder, not the sheet" do
    sign_in_as(users(:one))
    get dashboard_path

    assert_select "[data-controller='install'][data-install-url-value='#{install_sheet_path}']"
    assert_select "[data-install-target='sheet']", count: 0
  end

  test "the sheet is served on its own, also before signing in" do
    get install_sheet_path

    assert_response :success
    assert_select "dialog[data-install-target='sheet']"
    assert_select "[data-install-panel]", minimum: 4
    assert_no_match(/<html/, response.body, "solo la hoja, sin el layout")
  end

  test "the login page links the manifest, so Chrome on Android lets it install from there" do
    get new_session_path

    assert_select "link[rel='manifest']"
  end

  test "with a video for that phone the sheet offers it without signing in" do
    get install_sheet_path
    assert_select "[data-action='install#watch']", 0

    VideoTutorial.create!(title: "Instalar en iPhone", category: :primeros_pasos, roles: %w[consejero], install_platform: "ios", duration_seconds: 48,
                          file: { io: StringIO.new("video"), filename: "v.mp4", content_type: "video/mp4", identify: false })
    get install_sheet_path
    assert_select "[data-install-panel=ios] [data-action='install#watch']", text: "Ver video · 0:48"
    assert_select "[data-install-panel=android] [data-action='install#watch']", 0
    assert_select "video[data-platform=ios][src]", 1
  end

  test "only one video per phone" do
    file = { io: StringIO.new("video"), filename: "v.mp4", content_type: "video/mp4", identify: false }
    VideoTutorial.create!(title: "Uno", category: :primeros_pasos, roles: %w[joven], install_platform: "android", file: file)
    other = VideoTutorial.new(title: "Dos", category: :primeros_pasos, roles: %w[joven], install_platform: "android", file: file)
    assert_not other.valid?
    assert_includes other.errors.full_messages.join, "Ya hay otro video"
  end
end
