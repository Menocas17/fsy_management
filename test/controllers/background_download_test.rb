require "test_helper"

class BackgroundDownloadTest < ActionDispatch::IntegrationTest
  setup do
    Hallway.create!(name: "A1", position: 1, new_rooms: "018-019", new_rooms_capacity: 2)
    @ana = Participant.create!(first_name: "Ana", last_name: "Prueba", age: 15, stake: "bello_horizonte", ward: "la_rotonda",
                               shirt_number: "m", gender: "M", rol: "joven", room: "018")
    sign_in_as users(:one)
    post room_change_path(@ana), params: { cuarto: "019", desde: "018" }, as: :turbo_stream
    follow_permission if response.status == 422
    assert_response :success
  end

  test "saving pages for offline use neither shows nor spends the notice waiting for the next page" do
    get offline_pages_path, headers: { "Accept" => "application/json" }
    assert_nil response.headers["Set-Cookie"].to_s[/_session=/]

    get agenda_path, headers: { "X-Fsy-Warm" => "1" }
    assert_response :success
    assert_nil response.headers["Set-Cookie"].to_s[/_session=/]
    assert_select "#flash-messages [role=status]", count: 0

    get room_path("018")
    assert_select "#flash-messages [role=status]", text: /Ana Prueba pasó al cuarto 019/
  end

  private
    def follow_permission
      digest = response.body[/name="huella"[^>]*value="([^"]+)"/, 1]
      post room_change_path(@ana), params: { cuarto: "019", desde: "018", permiso: "1", huella: digest }, as: :turbo_stream
    end
end
