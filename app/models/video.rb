class Video < ApplicationRecord
  MAX_BYTES = 4.gigabytes
  CONTENT_TYPES = %w[video/mp4 video/quicktime video/webm].freeze
  POSTER_MAX_BYTES = 5.megabytes

  enum :audience, { todos: 0, staff: 1 }, prefix: true, validate: true

  has_one_attached :file
  has_one_attached :poster

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, length: { maximum: 2000 }
  validates :duration_seconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :file_is_a_video
  validate :poster_is_an_image

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  AUDIENCE_LABELS = { "todos" => "Todos", "staff" => "Solo el staff" }.freeze

  def self.visible_to(user)
    user&.participant&.joven? ? audience_todos : all
  end

  def audience_label
    AUDIENCE_LABELS.fetch(audience)
  end

  def duration_label
    return if duration_seconds.blank?

    hours, rest = duration_seconds.divmod(3600)
    minutes, seconds = rest.divmod(60)
    hours.positive? ? format("%d:%02d:%02d", hours, minutes, seconds) : format("%d:%02d", minutes, seconds)
  end

  private
    def file_is_a_video
      return errors.add(:base, "Elige el archivo del video.") unless file.attached?

      errors.add(:base, "El archivo tiene que ser un video MP4, MOV o WebM.") unless CONTENT_TYPES.include?(file.blob.content_type)
      errors.add(:base, "El video pesa más de #{MAX_BYTES / 1.gigabyte} GB.") if file.blob.byte_size > MAX_BYTES
    end

    def poster_is_an_image
      return unless poster.attached?

      errors.add(:base, "La portada tiene que ser una imagen.") unless poster.blob.content_type.to_s.start_with?("image/")
      errors.add(:base, "La portada pesa demasiado.") if poster.blob.byte_size > POSTER_MAX_BYTES
    end
end
