class ActivityLead < ApplicationRecord
  belongs_to :activity
  belongs_to :company
  # Sin participante, la dirigen los dos consejeros.
  belongs_to :participant, optional: true
end
