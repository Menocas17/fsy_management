require "test_helper"

class VideoTest < ActiveSupport::TestCase
  test "needs a title and a video file of an accepted type and size" do
    video = Video.new(title: "Baile")
    assert_not video.valid?
    assert_includes video.errors[:base], "Elige el archivo del video."

    video.file.attach(blob(content_type: "application/pdf", filename: "manual.pdf"))
    assert_not video.valid?
    assert_includes video.errors[:base], "El archivo tiene que ser un video MP4, MOV o WebM."

    video.file.attach(blob)
    assert video.valid?
  end

  test "shows its duration as minutes and seconds, or hours past the hour" do
    assert_equal "3:05", Video.new(duration_seconds: 185).duration_label
    assert_equal "1:02:10", Video.new(duration_seconds: 3730).duration_label
    assert_nil Video.new.duration_label
  end

  test "a joven sees only the videos for everyone" do
    everyone = create_video(audience: :todos)
    staff_only = create_video(audience: :staff)
    joven = User.new(participant: participants(:juan))
    counselor = User.new(participant: participants(:maria))

    assert_equal [ everyone ], Video.visible_to(joven).to_a
    assert_equal [ everyone, staff_only ].sort_by(&:id), Video.visible_to(counselor).to_a.sort_by(&:id)
  end

  private
    def blob(content_type: "video/mp4", filename: "baile.mp4")
      ActiveStorage::Blob.create_and_upload!(io: StringIO.new("video"), filename: filename, content_type: content_type, identify: false)
    end

    def create_video(audience:)
      Video.create!(title: "Baile #{audience}", audience: audience, file: blob)
    end
end
