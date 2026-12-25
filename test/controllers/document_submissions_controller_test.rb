require "test_helper"

class DocumentSubmissionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:one))
    @link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin")
    @juan = participants(:juan)
  end

  def submission(**attrs)
    @link.submissions.new({ participant: @juan, document_type: :cedula, document_number: "0011403101000A" }.merge(attrs)).tap do |record|
      record.document_photo.attach(io: file_fixture("tiny.png").open, filename: "doc.png", content_type: "image/png")
      record.save!
    end
  end

  test "the list filters by the stake and ward of the bishop's link" do
    submission
    other_link = BishopLink.create!(ward: "villa_flor", expires_on: Date.current + 10, created_by_name: "Admin")
    @link = other_link
    submission(participant: participants(:maria))

    get document_submissions_path(stake: "villa_flor")
    assert_select "[data-pending-submissions] > *", 1
    assert_select "[data-pending-submissions]", text: /#{participants(:maria).full_name}/

    get document_submissions_path(stake: "bello_horizonte", ward: "la_rotonda")
    assert_select "[data-pending-submissions] > *", 1
    assert_select "a[href*='vista=aprobados'][href*='ward=la_rotonda']"
  end

  test "creating a link logs it and shows it ready to copy" do
    assert_difference -> { AuditLog.where(category: :participantes, action: "created").count }, 1 do
      post bishop_links_path, params: { bishop_link: { ward: "ducuali", bishop_name: "Hno. Ruiz", expires_on: (Date.current + 5).strftime("%d/%m/%Y") } }
    end
    link = BishopLink.recent.first
    assert_equal "bello_horizonte", link.stake
    assert_redirected_to bishop_links_path(anchor: "enlace-#{link.id}")

    follow_redirect!
    assert_select "[data-bishop-link='#{link.id}'] input[value='#{bishop_form_url(link.token)}']"
  end

  test "a revoked link stops opening the form" do
    patch revoke_bishop_link_path(@link)

    assert @link.reload.revoked_at
    get bishop_form_path(@link.token)
    assert_response :not_found
  end

  test "the review list shows what waits, and approving puts the number on the ficha" do
    record = submission

    get document_submissions_path
    assert_response :success
    assert_select "[data-pending-submission='#{record.id}']", text: /Juan Pérez/

    assert_difference -> { AuditLog.where(category: :participantes, action: "updated").count }, 1 do
      patch approve_document_submission_path(record), params: { submission: { participant_id: @juan.id, document_type: "cedula", document_number: "001-140310-1000B" } }
    end
    assert_redirected_to document_submissions_path
    assert record.reload.approved?
    assert_equal "0011403101000B", @juan.reload.identity_document
    assert_not @juan.avatar.attached?
    assert_equal record.document_photo.blob, @juan.identity_document_photo.blob
  end

  test "a submission without a joven is assigned by the reviewer before approving" do
    record = submission(participant: nil, typed_name: "Juancito")

    get document_submissions_path
    assert_select "select[data-choose-joven='#{record.id}'] option", text: "Juan Pérez"

    patch approve_document_submission_path(record), params: { submission: { participant_id: "", document_type: "cedula", document_number: "0011403101000A" } }
    assert record.reload.pending?

    patch approve_document_submission_path(record), params: { submission: { participant_id: @juan.id, document_type: "cedula", document_number: "0011403101000A" } }
    assert record.reload.approved?
    assert_equal @juan, record.participant
  end

  test "discarding leaves the ficha alone" do
    record = submission
    patch discard_document_submission_path(record)

    assert record.reload.discarded?
    assert_nil @juan.reload.identity_document
    get document_submissions_path(vista: "descartados")
    assert_select "[data-reviewed-submissions='descartados']", text: /Juan Pérez/
  end

  test "the photos go through a link that expires" do
    record = submission
    get photo_document_submission_path(record, kind: "documento")
    assert_response :redirect
    assert_match %r{/rails/active_storage/}, response.location

    get photo_document_submission_path(record, kind: "retrato")
    assert_response :not_found
  end

  test "without full access nothing here opens" do
    record = submission
    consejera = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_in_as(consejera)

    get document_submissions_path
    assert_redirected_to dashboard_path
    get bishop_links_path
    assert_redirected_to dashboard_path
    get photo_document_submission_path(record, kind: "documento")
    assert_redirected_to dashboard_path
    patch approve_document_submission_path(record)
    assert record.reload.pending?
  end

  test "what a link asks can be chosen when creating it and changed later" do
    post bishop_links_path, params: { bishop_link: { ward: "ducuali", expires_on: (Date.current + 5).strftime("%d/%m/%Y"), requests: "solo_foto" } }
    link = BishopLink.recent.first
    assert link.asks_solo_foto?

    assert_difference -> { AuditLog.where(category: :participantes, action: "updated").count }, 1 do
      patch bishop_link_path(link), params: { bishop_link: { requests: "ambos" } }
    end
    assert link.reload.asks_ambos?
    follow_redirect!
    assert_select "select[data-link-requests='#{link.id}'] option[selected][value='ambos']"
  end

  test "approving a photo-only submission puts the photo on the ficha and leaves the number alone" do
    record = @link.submissions.new(participant: @juan, includes_document: false)
    record.portrait.attach(io: file_fixture("tiny.png").open, filename: "foto.png", content_type: "image/png")
    record.save!

    get document_submissions_path
    assert_select "[data-pending-submission='#{record.id}'] [data-portrait-only]"
    assert_select "[data-pending-submission='#{record.id}'] input[name='submission[document_number]']", 0

    patch approve_document_submission_path(record), params: { submission: { participant_id: @juan.id } }
    assert record.reload.approved?
    assert @juan.reload.avatar.attached?
    assert_nil @juan.identity_document
    assert_match "ya tiene su foto en la ficha", flash[:notice]
  end
end
