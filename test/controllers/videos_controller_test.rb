require "test_helper"

class VideosControllerTest < ActionDispatch::IntegrationTest
  setup do
    @joven = User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  test "full access uploads a video with the signed ids the browser sends, and it is logged" do
    sign_in_as(users(:one))
    get new_video_path
    assert_response :success
    assert_select "#video-form[data-video-upload-required-value=true]"

    assert_difference -> { Video.count }, 1 do
      post videos_path, params: { video: { title: "Baile de bienvenida", description: "Se practica el lunes.", audience: "todos",
                                           file: blob.signed_id, poster: blob(content_type: "image/jpeg", filename: "portada.jpg").signed_id,
                                           duration_seconds: "185" } }
    end

    video = Video.recent.first
    assert_redirected_to video_path(video)
    assert video.poster.attached?
    assert_equal 185, video.duration_seconds
    assert_equal "Administrador del sistema", video.uploaded_by_name
    assert_equal "Subió el video «Baile de bienvenida»", AuditLog.videos.recent.first.summary

    get video_path(video)
    assert_select "video[data-video-player][poster] source[type='video/mp4']"
    assert_select "[data-video]", text: /Se practica el lunes\./
  end

  test "without a file nothing is saved" do
    sign_in_as(users(:one))

    assert_no_difference -> { Video.count } do
      post videos_path, params: { video: { title: "Sin archivo", audience: "todos" } }
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /Elige el archivo del video\./
  end

  test "editing without picking another file keeps the video and its poster" do
    sign_in_as(users(:one))
    video = Video.create!(title: "Baile", file: blob, poster: blob(content_type: "image/jpeg", filename: "p.jpg"), duration_seconds: 60)
    file_id = video.file.blob.id

    patch video_path(video), params: { video: { title: "Baile final", audience: "staff", file: "" } }

    assert_redirected_to video_path(video)
    video.reload
    assert_equal [ "Baile final", "staff", file_id, 60 ], [ video.title, video.audience, video.file.blob.id, video.duration_seconds ]
    assert video.poster.attached?
  end

  test "removing a video takes it away and logs it" do
    sign_in_as(users(:one))
    video = Video.create!(title: "Baile", file: blob)

    assert_difference -> { Video.count }, -1 do
      delete video_path(video)
    end
    assert_redirected_to videos_path
    assert_equal "Quitó el video «Baile»", AuditLog.videos.recent.first.summary
  end

  test "a joven sees only the videos for everyone, and can't upload" do
    everyone = Video.create!(title: "Baile de todos", file: blob)
    staff_only = Video.create!(title: "Ensayo del staff", audience: :staff, file: blob)
    sign_in_as(@joven)

    get videos_path
    assert_response :success
    assert_select "[data-video-card='#{everyone.id}']", 1
    assert_select "[data-video-card='#{staff_only.id}']", 0
    assert_select "a[href='#{new_video_path}']", 0

    get video_path(everyone)
    assert_response :success
    get video_path(staff_only)
    assert_redirected_to videos_path

    get new_video_path
    assert_response :redirect
    assert_no_difference -> { Video.count } do
      post videos_path, params: { video: { title: "X", audience: "todos", file: blob.signed_id } }
    end
  end

  test "staff without full access watch every video but don't manage them" do
    staff_only = Video.create!(title: "Ensayo del staff", audience: :staff, file: blob)
    sign_in_as(@counselor)

    get video_path(staff_only)
    assert_response :success
    assert_select "a[href='#{edit_video_path(staff_only)}']", 0

    assert_no_difference -> { Video.count } do
      delete video_path(staff_only)
    end
    assert_redirected_to videos_path
  end

  test "with nothing uploaded the page says so" do
    sign_in_as(@counselor)
    get videos_path
    assert_select "[data-empty-state='videos']"
  end

  private
    def blob(content_type: "video/mp4", filename: "baile.mp4")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new("video"), filename: filename, content_type: content_type, identify: false)
    end
end
