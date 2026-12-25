require "test_helper"

class PageVisitsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @director = Participant.create!(first_name: "Dora", last_name: "Vega", age: 45, stake: "las_americas", shirt_number: "m", gender: "M", rol: :director)
    @director_user = User.create!(email_address: "dora@fsy.com", password: "Directora1!", participant: @director)
    @joven = participants(:juan)
  end

  test "each page someone opens is noted with who, which page, the ficha, the IP and the device" do
    sign_in_as @director_user
    assert_difference -> { PageVisit.count }, 1 do
      get participant_path(@joven), headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/604.1" }
    end

    visit = PageVisit.last
    assert_equal @director_user, visit.user
    assert_equal "Dora Vega", visit.actor_name
    assert_equal @joven.id, visit.participant_id
    assert_equal participant_path(@joven), visit.path
    assert_equal "127.0.0.1", visit.ip_address
    assert visit.title.present?
  end

  test "frames, the service worker and non-pages are not visits" do
    sign_in_as @director_user
    assert_no_difference -> { PageVisit.count } do
      get participant_path(@joven), headers: { "Turbo-Frame" => "algo" }
      get participant_path(@joven), headers: { "X-Fsy-Warm" => "1" }
      get checkins_roster_path, headers: { "Accept" => "application/json" }
    end
  end

  test "the superadmin's own pages are not noted, and nobody else can see the visits" do
    sign_in_as users(:one)
    assert_no_difference -> { PageVisit.count } do
      get participant_path(@joven)
    end

    sign_in_as @director_user
    get page_visits_path
    assert_redirected_to dashboard_path
  end

  test "the superadmin sees who opened what, by account and by ficha" do
    sign_in_as @director_user
    get participant_path(@joven)
    get dashboard_path

    sign_in_as users(:one)
    get page_visits_path
    assert_response :success
    assert_select "[data-page-visit]", 2
    assert_select "[data-page-visit]", text: /Dora Vega/

    get page_visits_path(ficha: @joven.id)
    assert_select "[data-page-visit]", 1
    assert_select "[data-visit-scope]", text: /#{@joven.full_name}/

    get page_visits_path(persona: @director_user.id, query: "nadie así")
    assert_select "[data-page-visit]", 0

    get participant_path(@joven)
    assert_select "a[data-ficha-visits][href='#{page_visits_path(ficha: @joven.id)}']"
  end

  test "visits older than the retention are removed" do
    old = PageVisit.create!(actor_name: "X", path: "/", created_at: (PageVisit::KEEP_FOR + 1.day).ago)
    recent = PageVisit.create!(actor_name: "Y", path: "/", created_at: 1.day.ago)
    PageVisitCleanupJob.perform_now
    assert_not PageVisit.exists?(old.id)
    assert PageVisit.exists?(recent.id)
  end

  test "a page Turbo had prefetched is noted when the browser says it was opened" do
    sign_in_as @director_user
    get dashboard_path
    assert_select "meta[name='page-visit-url'][content='#{page_visits_path}']"

    assert_difference -> { PageVisit.count }, 1 do
      post page_visits_path, params: { path: participant_path(@joven), title: "Juan" }, as: :json
    end
    assert_response :no_content
    assert_equal [ @joven.id, "Juan", @director_user.id ], PageVisit.last.values_at(:participant_id, :title, :user_id)

    assert_no_difference -> { PageVisit.count } do
      post page_visits_path, params: { path: "https://otro.sitio/x" }, as: :json
      post page_visits_path, params: { path: "//otro.sitio/x" }, as: :json
    end
  end

  test "the prefetch itself is not a visit, and the superadmin's pages don't ask for the beacon" do
    sign_in_as @director_user
    assert_no_difference -> { PageVisit.count } do
      get participant_path(@joven), headers: { "X-Sec-Purpose" => "prefetch" }
    end

    sign_in_as users(:one)
    get dashboard_path
    assert_select "meta[name='page-visit-url']", false
    assert_no_difference -> { PageVisit.count } do
      post page_visits_path, params: { path: dashboard_path }, as: :json
    end
  end
end
