class MyCompaniesController < ApplicationController
  allow_jovenes
  def show
    @participant = Current.user.participant
    return redirect_to(helpers.my_company_link || dashboard_path) unless @participant&.joven?

    @coming_soon = Current.user.company_coming_soon?
    return if @coming_soon

    @company = @participant.company
    return unless @company

    @summary = CompanySummary.new(@company)
    @counselors = @company.counselors_in_order
    @companions = @company.participants.where.not(id: @participant.id).order(:first_name, :last_name).to_a
  end
end
