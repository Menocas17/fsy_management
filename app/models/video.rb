class Video < ApplicationRecord
  MAX_BYTES = 4.gigabytes
  CONTENT_TYPES = %w[video/mp4 video/quicktime video/webm].freeze
  POSTER_MAX_BYTES = 5.megabytes

  include PlayableVideo

  enum :audience, { todos: 0, staff: 1 }, prefix: true, validate: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }

  AUDIENCE_LABELS = { "todos" => "Todos", "staff" => "Solo el staff" }.freeze

  def self.visible_to(user)
    user&.participant&.joven? ? audience_todos : all
  end

  def audience_label
    AUDIENCE_LABELS.fetch(audience)
  end
end
