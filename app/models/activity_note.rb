class ActivityNote < ApplicationRecord
  MAX_LENGTH = 5000

  belongs_to :activity
  belongs_to :participant, optional: true

  scope :of_the_hotel, -> { where(participant_id: nil) }

  validates :body, length: { maximum: MAX_LENGTH * 4 }

  def self.write(activity, participant, text, base:)
    note = create_or_find_by!(activity: activity, participant: participant)
    note.with_lock { note.update(body: note.merge(text, base)) }
    note
  end

  def version
    updated_at.utc.iso8601(6)
  end

  # Un teléfono sin señal puede traer un texto que no conocía lo escrito en otro: se conservan los dos.
  def merge(text, base)
    return text if body.blank? || base == version || text.start_with?(body)

    [ body, text.presence ].compact.join("\n\n")
  end
end
