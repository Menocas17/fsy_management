class ActivityLeadsController < ApplicationController
  include ActivityLeadsHelper

  before_action :require_company_revealed!
  before_action :require_leads!

  def index
    @activities_by_day = Activity.where.not(company_lead: :nadie).chronological.group_by(&:day)
    allow_offline_copy
  end

  def update
    activity = Activity.where.not(company_lead: :nadie).find(params[:activity_id])
    return head :unprocessable_entity unless company_leads.choose(activity, params[:who].to_s)

    render json: { mine: CompanyLeads.mine(Current.user.participant).exists?(activity_id: activity.id) }
  end

  private
    def require_leads!
      redirect_to agenda_path, alert: "Solo los consejeros de una compañía se reparten las actividades." unless company_leads
    end
end
