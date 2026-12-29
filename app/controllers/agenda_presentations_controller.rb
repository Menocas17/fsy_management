class AgendaPresentationsController < ApplicationController
  layout "presentation"

  def show
    @presentation = AgendaPresentation.new(viewer: Current.user)
    @start_day = @presentation.starting_day(params[:fecha])
  end
end
