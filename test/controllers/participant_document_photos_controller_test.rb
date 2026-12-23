require "test_helper"

class ParticipantDocumentPhotosControllerTest < ActionDispatch::IntegrationTest
  setup do
    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    @juan = participants(:juan)
  end

  def photo
    fixture_file_upload("tiny.png", "image/png")
  end

  def staff(rol, area: nil)
    person = Participant.create!(first_name: "Persona", last_name: rol.to_s.titleize, age: 25, stake: "bello_horizonte",
                                 shirt_number: "m", gender: "H", rol: rol, logistics_area: area)
    sign_in_as(User.create!(email_address: "#{person.id}@fsy.com", password: "Password1!", participant: person))
  end

  test "full access uploads it from the ficha, sees it through an expiring link and can remove it" do
    sign_in_as(users(:one))

    assert_difference -> { AuditLog.where(category: :participantes).count }, 1 do
      patch participant_document_photo_path(@juan), params: { identity_document_photo: photo }
    end
    assert @juan.reload.identity_document_photo.attached?

    get participant_path(@juan)
    assert_select "[data-identity-photo] a[data-identity-photo-link]"

    get participant_document_photo_path(@juan)
    assert_response :redirect
    assert_match "rails/active_storage", response.location

    delete participant_document_photo_path(@juan)
    assert_not @juan.reload.identity_document_photo.attached?
  end

  test "registro sees and changes it; a counselor does not even see the block" do
    staff(:logistica, area: LogisticsArea.create!(name: "Registro", checkin: true))
    patch participant_document_photo_path(@juan), params: { identity_document_photo: photo }
    assert @juan.reload.identity_document_photo.attached?
    get participant_document_photo_path(@juan)
    assert_response :redirect
    assert_no_match %r{/participants/}, response.location

    staff(:consejero)
    get participant_document_photo_path(@juan)
    assert_redirected_to dashboard_path
    patch participant_document_photo_path(@juan), params: { identity_document_photo: photo }
    assert_redirected_to participant_path(@juan)
  end

  test "only images are taken" do
    sign_in_as(users(:one))
    text = Rack::Test::UploadedFile.new(StringIO.new("no soy una foto"), "text/plain", original_filename: "nota.txt")
    patch participant_document_photo_path(@juan), params: { identity_document_photo: text }
    assert_not @juan.reload.identity_document_photo.attached?
    assert_match "imagen", flash[:alert]
  end
end
