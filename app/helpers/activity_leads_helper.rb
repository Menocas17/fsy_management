module ActivityLeadsHelper
  def company_leads
    return @company_leads if defined?(@company_leads)

    user = Current.user
    company = user.participant.company if user.participant&.consejero? && !user.company_hidden?
    @company_leads = company && CompanyLeads.new(company, jovenes_hidden: user.jovenes_hidden?)
  end
end
