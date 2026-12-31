class CompanyLeads
  BOTH = "los-dos".freeze

  attr_reader :company

  def initialize(company, jovenes_hidden: false)
    @company = company
    @jovenes_hidden = jovenes_hidden
  end

  def self.mine(participant)
    return ActivityLead.none unless participant&.company_id

    leads = ActivityLead.joins(:activity).where(company_id: participant.company_id)
    if participant.joven?
      leads.merge(Activity.company_lead_joven).where(participant_id: participant.id)
    elsif participant.consejero?
      leads.merge(Activity.company_lead_consejeros).where(participant_id: [ participant.id, nil ])
    else
      ActivityLead.none
    end
  end

  def jovenes_hidden?
    @jovenes_hidden
  end

  def counselors
    @counselors ||= company.counselors.order(:gender, :first_name).to_a
  end

  def jovenes
    @jovenes ||= jovenes_hidden? ? [] : company.participants.coming.order(:first_name, :last_name).to_a
  end

  def options_for(activity)
    return jovenes.map { |joven| [ joven.id, joven.full_name ] } if activity.company_lead_joven?

    names = counselors.map { |counselor| [ counselor.id, counselor.first_name ] }
    names.many? ? names + [ [ BOTH, "Los dos" ] ] : names
  end

  def chosen(activity)
    return unless (lead = leads[activity.id])

    value = lead.participant_id || BOTH
    value if options_for(activity).any? { |option, _| option == value }
  end

  def choose(activity, value)
    if value.blank?
      ActivityLead.where(activity: activity, company: company).delete_all
    elsif options_for(activity).any? { |option, _| option == value }
      ActivityLead.upsert({ activity_id: activity.id, company_id: company.id, participant_id: (value unless value == BOTH) },
                          unique_by: %i[activity_id company_id])
    else
      return false
    end
    @leads = nil
    true
  end

  private
    def leads
      @leads ||= ActivityLead.where(company: company).index_by(&:activity_id)
    end
end
