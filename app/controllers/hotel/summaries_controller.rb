class Hotel::SummariesController < Hotel::BaseController
  def show
    @summary = HotelSummary.new
  end
end
