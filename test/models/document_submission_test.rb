require "test_helper"

class DocumentSubmissionTest < ActiveSupport::TestCase
  setup do
    @link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin")
    @juan = participants(:juan)
  end

  def submission(**attrs)
    @link.submissions.new({ participant: @juan, document_type: :cedula, document_number: "001-140310-1000A" }.merge(attrs)).tap do |record|
      record.document_photo.attach(io: file_fixture("tiny.png").open, filename: "doc.png", content_type: "image/png")
    end
  end

  test "the link takes its stake from the ward" do
    assert_equal "bello_horizonte", @link.stake
    assert_equal "Barrio La Rotonda · Bello Horizonte", @link.place_label
  end

  test "a link opens only while active" do
    assert_equal @link, BishopLink.find_active(@link.token)
    @link.update!(expires_on: Date.current - 1)
    assert_nil BishopLink.find_active(@link.token)
    @link.update!(expires_on: Date.current + 1, revoked_at: Time.current)
    assert_nil BishopLink.find_active(@link.token)
    assert_nil BishopLink.find_active("")
  end

  test "the cédula is stored without dashes and must look like one" do
    record = submission
    assert record.valid?
    assert_equal "0011403101000A", record.document_number
    assert_equal "001-140310-1000A", record.formatted_document_number

    bad = submission(document_number: "12345")
    assert_not bad.valid?
    assert_match "no parece una cédula", bad.errors.full_messages.to_sentence
  end

  test "a partida keeps its words, and an invalid type is an error, not a crash" do
    assert_equal "Tomo 12 Folio 34", submission(document_type: :partida, document_number: "  Tomo 12   Folio 34 ").tap(&:validate).document_number
    assert_not submission(document_type: "otro").valid?
  end

  test "the document photo is required and must be an image" do
    record = @link.submissions.new(participant: @juan, document_type: :pasaporte, document_number: "C1234567")
    assert_not record.valid?
    record.document_photo.attach(io: file_fixture("manual.pdf").open, filename: "doc.pdf", content_type: "application/pdf")
    assert_not record.valid?
    assert_match "tiene que ser una imagen", record.errors.full_messages.to_sentence
  end

  test "someone must be chosen or named" do
    record = submission(participant: nil)
    assert_not record.valid?
    record.typed_name = "Pedro Ruiz"
    assert record.valid?
    assert record.issues.first[:blocking]
  end

  test "a number already on another ficha blocks the approval" do
    participants(:maria).update_columns(identity_document: "0011403101000A")
    record = submission.tap(&:save!)

    assert record.blocking?
    assert_not record.approve!(by_name: "Admin", use_portrait: false)
    assert_nil @juan.reload.identity_document
  end

  test "approving puts the number on the ficha and, if asked, the portrait as its photo" do
    @juan.update_columns(birth_date: Date.new(2010, 3, 15))
    record = submission
    record.portrait.attach(io: file_fixture("tiny.png").open, filename: "cara.png", content_type: "image/png")
    record.save!

    assert record.issues.any? { |issue| issue[:text].include?("nació el 14/03/2010") }, "the cédula's date differs from the ficha's"
    assert record.approve!(by_name: "Admin", use_portrait: true)
    assert record.approved?
    assert_equal "0011403101000A", @juan.reload.identity_document
    assert @juan.avatar.attached?
    assert_equal record.portrait.blob, @juan.avatar.blob
  end
end
