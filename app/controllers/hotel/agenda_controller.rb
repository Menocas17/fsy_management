class Hotel::AgendaController < Hotel::BaseController
  def show
    @days = Activity.event_days.to_a
    @day = (parse_date(params[:dia]) || Date.current).clamp(@days.first, @days.last)
    @full = params[:vista] == "completa"
    activities = Activity.for_day(@day)
    @total = activities.size
    @activities = @full ? activities : activities.for_hotel
  end

  private
    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
end
