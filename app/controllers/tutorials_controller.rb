class TutorialsController < ApplicationController
  allow_jovenes
  before_action :require_tutorial
  skip_before_action :block_writes_while_viewing_as

  def create
    tutorial = Tutorial.new(Current.user, preview: Current.viewing_as?)
    return render json: { steps: tutorial.welcome_steps } if params[:short]

    Tutorial.welcome_alert_for(Current.user) unless Current.viewing_as?
    render json: { steps: tutorial.steps }
  end

  def update
    Tutorial.finish!(Current.user) unless Current.viewing_as?
    head :no_content
  end

  private
    def require_tutorial
      head :forbidden unless Tutorial.available_to?(Current.user)
    end
end
