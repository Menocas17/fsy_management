class InfirmaryChartsController < ApplicationController
  include InfirmaryChart

  before_action :require_infirmary_viewer!
  before_action :require_infirmary_revealed!

  def show
    load_infirmary_chart(practice_participant(params[:participant_id]) || Participant.jovenes.find(params[:participant_id]))
    @note = InfirmaryNote.new
  end
end
