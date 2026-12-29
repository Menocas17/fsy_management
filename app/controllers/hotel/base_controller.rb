class Hotel::BaseController < ApplicationController
  allow_hotel
  layout "hotel"
  before_action :require_hotel_viewer!

  private
    def require_hotel_viewer!
      redirect_to dashboard_path, alert: "Esa parte es del personal del hotel." unless Current.user.hotel_viewer?
    end
end
