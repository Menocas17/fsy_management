require "test_helper"

class GettingStartedControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_in_as(@user)
  end

  test "the home lists what is missing and drops the card once everything is done" do
    tutorial = create_tutorial
    get dashboard_path
    assert_select "[data-getting-started] [data-step]", 3
    assert_select "[data-getting-started] [data-done=true]", 0

    patch getting_started_path(installed: 1), as: :json
    assert_response :no_content
    get video_tutorial_path(tutorial)
    get dashboard_path
    assert_select "[data-step=install][data-done=true]"
    assert_select "[data-step=video][data-done=true]"
    assert_select "[data-step=push][data-done=false] a[href='#{settings_path}#settings-push']"

    PushSubscription.register!(user: @user, endpoint: "https://push.example.com/1", p256dh: "a", auth: "b")
    get dashboard_path
    assert_select "[data-getting-started]", 0
  end

  test "without videos for their role that step isn't asked" do
    get dashboard_path
    assert_select "[data-getting-started] [data-step]", 2
  end

  test "«No mostrar más» hides it for good" do
    patch getting_started_path(hidden: 1)
    assert_redirected_to dashboard_path
    follow_redirect!
    assert_select "[data-getting-started]", 0
  end

  test "watching how to install doesn't count as a video of their role" do
    get video_tutorial_path(create_tutorial(install_platform: "ios"))
    assert_response :success
    assert_nil @user.reload.video_tutorial_seen_at
  end

  test "a joven has it too, and the page carries the notifications prompt" do
    sign_in_as User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    get dashboard_path
    assert_select "[data-getting-started] [data-step=install] button[data-install-open]"
    assert_select "dialog[data-push-prompt]", 1
  end

  test "under «Ver como» there is neither the card nor the prompt" do
    sign_in_as(users(:one))
    post view_as_path(participant_id: participants(:maria).id)
    get dashboard_path
    assert_select "[data-getting-started]", 0
    assert_select "dialog[data-push-prompt]", 0
  end

  private
    def create_tutorial(**attributes)
      VideoTutorial.create!(title: "Conteo", category: :cuidado, roles: %w[consejero],
                            file: { io: StringIO.new("video"), filename: "v.mp4", content_type: "video/mp4", identify: false }, **attributes)
    end
end
