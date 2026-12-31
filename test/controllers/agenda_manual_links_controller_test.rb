require "test_helper"

class AgendaManualLinksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @joven = User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    %w[lideres joven].each do |kind|
      Manual.for(kind).tap { |manual| manual.file.attach(fixture_file_upload("manual.pdf", "application/pdf")) }.save!
    end
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Noche de hogar", category: :devocional, date: @day.to_s, start_time: "16:00", end_time: "16:45")
  end

  def link_pages(lideres: 12, joven: 5)
    @activity.update!(lideres_manual_page: lideres, joven_manual_page: joven)
  end

  test "whoever manages the agenda links each activity without sending an alert" do
    sign_in_as(users(:one))
    get agenda_manual_links_path
    assert_select "[data-manual-links-row='#{@activity.id}'] input[type='number']", 2

    assert_difference -> { AuditLog.where(category: :agenda).count }, 1 do
      assert_no_difference -> { Alert.count } do
        patch agenda_manual_links_path, params: { pages: { @activity.id => { lideres: "12", joven: "" } } }
      end
    end
    assert_redirected_to agenda_manual_links_path
    assert_equal [ 12, nil ], @activity.reload.values_at(:lideres_manual_page, :joven_manual_page)

    assert_no_difference -> { AuditLog.count } do
      patch agenda_manual_links_path, params: { pages: { @activity.id => { lideres: "12", joven: "" } } }
    end

    patch agenda_manual_links_path, params: { pages: { @activity.id => { lideres: "-3", joven: "abc", title: "Otro" } } }
    assert_equal [ 12, nil, "Noche de hogar" ], @activity.reload.values_at(:lideres_manual_page, :joven_manual_page, :title)

    patch agenda_manual_links_path, params: { pages: { @activity.id => { lideres: "" } } }
    assert_nil @activity.reload.lideres_manual_page
  end

  test "nobody else can open it nor change a page" do
    [ @counselor, @joven ].each do |user|
      sign_in_as(user)
      get agenda_manual_links_path
      assert_response :redirect
      patch agenda_manual_links_path, params: { pages: { @activity.id => { lideres: "3" } } }
      assert_nil @activity.reload.lideres_manual_page
    end
  end

  test "the activity opens each manual on its page, and a joven only gets theirs" do
    link_pages
    sign_in_as(@counselor)
    get agenda_activity_path(@activity)
    assert_select "a[data-manual-section='lideres'][href*='pagina=12']", text: /página 12/
    assert_select "a[data-manual-section='joven'][href*='pagina=5']"

    sign_in_as(@joven)
    get agenda_activity_path(@activity)
    assert_select "a[data-manual-section='joven']"
    assert_select "a[data-manual-section='lideres']", false
  end

  test "without a page or without the PDF there is no link" do
    link_pages(joven: nil)
    Manual.for(:lideres).file.purge
    sign_in_as(@counselor)
    get agenda_activity_path(@activity)
    assert_select "[data-manual-sections]", false
  end

  test "the reader gets the page and goes back to the activity" do
    link_pages
    sign_in_as(@counselor)
    get agenda_activity_path(@activity)
    link = css_select("a[data-manual-section='lideres']").first["href"]
    assert_equal({ "pagina" => "12", "seccion" => "Noche de hogar" }, Rack::Utils.parse_query(URI(link).query).slice("pagina", "seccion"))
    get link
    assert_select "a[href='#{agenda_path(date: @day, activity_id: @activity.id)}']"
  end

  test "replacing a linked manual asks to check the links" do
    sign_in_as(users(:one))
    replace = -> { patch upload_manual_path(:lideres), params: { file: fixture_file_upload("manual.pdf", "application/pdf") } }
    replace.call
    assert_no_match "Revisa los enlaces", flash[:notice]

    link_pages
    replace.call
    assert_match "Revisa los enlaces de la agenda", flash[:notice]
  end
end
