class TaskCheck < ApplicationRecord
  belongs_to :activity_task
  belongs_to :company, optional: true
  belongs_to :participant, optional: true

  # Los dos consejeros de una compañía comparten la lista; los demás llevan la suya.
  def self.shared_company_id(participant)
    participant.company_id if participant.consejero?
  end

  def self.kept_by(participant)
    company_id = shared_company_id(participant)
    company_id ? where(company_id: company_id) : where(company_id: nil, participant_id: participant.id)
  end

  def self.mark(task, participant, done)
    company_id = shared_company_id(participant)
    check = if company_id
      create_with(participant: participant).create_or_find_by!(activity_task: task, company_id: company_id)
    else
      create_or_find_by!(activity_task: task, participant: participant, company_id: nil)
    end
    check.update!(done: done, participant: participant)
    check
  end

  def version
    updated_at.utc.iso8601(6)
  end
end
