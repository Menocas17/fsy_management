require "test_helper"

class VideoTutorialsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @joven = User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  test "full access uploads a tutorial for some roles, and it is logged" do
    sign_in_as(users(:one))
    get new_video_tutorial_path
    assert_response :success
    assert_select "#video-tutorial-form[data-video-upload-param-value=video_tutorial]"
    assert_select "input[name='video_tutorial[roles][]'][value=joven][checked]", 0

    assert_difference -> { VideoTutorial.count }, 1 do
      post video_tutorials_path, params: { video_tutorial: { title: "Cambiar de cuarto", category: "cuartos", description: "1. Toca «Buscar».", permission: "",
                                                            roles: [ "", "director", "coordinador", "inventado" ], file: blob.signed_id,
                                                            poster: blob(content_type: "image/jpeg", filename: "portada.jpg").signed_id, duration_seconds: "34" } }
    end

    tutorial = VideoTutorial.last
    assert_redirected_to video_tutorial_path(tutorial)
    assert_equal [ %w[director coordinador], nil, "Administrador del sistema" ], [ tutorial.roles, tutorial.permission, tutorial.uploaded_by_name ]
    assert_equal "Subió el tutorial «Cambiar de cuarto»", AuditLog.tutoriales.recent.first.summary

    get video_tutorial_path(tutorial)
    assert_select "video[data-video-player][poster] source[type='video/mp4']"
    assert_select "[data-tutorial]", text: /Toca «Buscar»/
  end

  test "without any role nothing is saved" do
    sign_in_as(users(:one))
    assert_no_difference -> { VideoTutorial.count } do
      post video_tutorials_path, params: { video_tutorial: { title: "Sin rol", category: "cuartos", roles: [ "" ], file: blob.signed_id } }
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert] p", text: "Elige al menos un rol."
  end

  test "each person sees only the tutorials of their role, grouped by what they are for" do
    mine = create_tutorial(title: "Mi compañía", category: :compania, roles: %w[consejero])
    others = create_tutorial(title: "Mi QR", category: :primeros_pasos, roles: %w[joven])
    sign_in_as(@counselor)

    get video_tutorials_path
    assert_select "[data-tutorial-category=compania] [data-tutorial-card='#{mine.id}']", 1
    assert_select "[data-tutorial-category]", 1
    assert_select "a[href='#{new_video_tutorial_path}']", 0
    get video_tutorial_path(others)
    assert_redirected_to video_tutorials_path

    sign_in_as(@joven)
    get video_tutorial_path(others)
    assert_response :success
    get video_tutorial_path(mine)
    assert_redirected_to video_tutorials_path
  end

  test "a tutorial for a permission stays hidden from whoever lacks it" do
    hidden = create_tutorial(roles: %w[consejero], permission: "ordenar_cuartos")
    sign_in_as(@counselor)

    get video_tutorials_path
    assert_select "[data-empty-state='video-tutorials']"
    get video_tutorial_path(hidden)
    assert_redirected_to video_tutorials_path

    @counselor.update!(access_grants: %w[total])
    get video_tutorials_path
    assert_select "[data-tutorial-card='#{hidden.id}']", 1
  end

  test "the hotel watches only what is made for it, and whoever handles the meals theirs" do
    theirs = create_tutorial(title: "Escanear al entregar", category: :logistica, roles: %w[hotel])
    meals = create_tutorial(title: "Las comidas", category: :logistica, roles: %w[consejero logistica], permission: "comidas")
    sign_in_as(User.create!(hotel_name: "Cocina", email_address: "cocina@hotel.test", password: User.random_password))
    get video_tutorials_path
    assert_equal [ theirs.id ], css_select("[data-tutorial-card]").map { |card| card["data-tutorial-card"] }
    get video_tutorial_path(theirs)
    assert_response :success
    get video_tutorial_path(meals)
    assert_redirected_to video_tutorials_path
    get new_video_tutorial_path
    assert_redirected_to agenda_path

    sign_in_as(@counselor)
    get video_tutorials_path
    assert_select "[data-tutorial-card]", 0
    @counselor.update!(access_grants: %w[comidas])
    get video_tutorials_path
    assert_select "[data-tutorial-card]", 1
    assert_select "[data-tutorial-card='#{meals.id}']"
  end

  test "full access starts with their own and can switch to every role" do
    other = create_tutorial(roles: %w[joven])
    @counselor.update!(access_grants: %w[total])
    sign_in_as(@counselor)

    get video_tutorials_path
    assert_select "[data-tutorial-card]", 0
    get video_tutorials_path(ver: "todos")
    assert_select "[data-tutorial-card='#{other.id}']", text: /Joven/
  end

  test "without full access nobody uploads, edits or removes, and ver=todos changes nothing" do
    tutorial = create_tutorial(roles: %w[joven])
    sign_in_as(@counselor)

    get video_tutorials_path(ver: "todos")
    assert_select "[data-tutorial-card]", 0
    get edit_video_tutorial_path(tutorial)
    assert_redirected_to video_tutorials_path
    patch video_tutorial_path(tutorial), params: { video_tutorial: { title: "X" } }
    assert_no_difference -> { VideoTutorial.count } do
      delete video_tutorial_path(tutorial)
      post video_tutorials_path, params: { video_tutorial: { title: "X", roles: [ "joven" ], file: blob.signed_id } }
    end
    assert_equal "Tutorial", tutorial.reload.title
  end

  test "editing keeps the file, and removing logs it" do
    sign_in_as(users(:one))
    tutorial = create_tutorial(duration_seconds: 34)
    file_id = tutorial.file.blob.id

    patch video_tutorial_path(tutorial), params: { video_tutorial: { title: "Otro nombre", category: "logistica", permission: "inventario", roles: [ "logistica" ], file: "" } }
    assert_equal [ "Otro nombre", "logistica", "inventario", file_id, 34 ],
                 tutorial.reload.then { [ _1.title, _1.category, _1.permission, _1.file.blob.id, _1.duration_seconds ] }

    assert_difference -> { VideoTutorial.count }, -1 do
      delete video_tutorial_path(tutorial)
    end
    assert_equal "Quitó el tutorial «Otro nombre»", AuditLog.tutoriales.recent.first.summary
  end

  test "every permission is one an account can answer" do
    VideoTutorial::PERMISSIONS.each_value { |(_, check)| assert_includes [ true, false ], !!@counselor.public_send(check) }
    assert_equal VideoTutorial.categories.keys.sort, VideoTutorial::CATEGORY_LABELS.keys.sort
    assert_equal VideoTutorial.categories.keys.sort, VideoTutorialsHelper::CATEGORY_STYLES.keys.sort
  end

  private
    def create_tutorial(title: "Tutorial", roles: %w[consejero], **attributes)
      VideoTutorial.create!(title: title, roles: roles, file: blob, **attributes)
    end

    def blob(content_type: "video/mp4", filename: "tutorial.mp4")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new("video"), filename: filename, content_type: content_type, identify: false)
    end
end
