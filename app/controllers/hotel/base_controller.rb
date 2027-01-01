class Hotel::BaseController < ApplicationController
  allow_hotel
  before_action :require_hotel!

  private
    def require_hotel!
      redirect_to dashboard_path, alert: "Esa parte es del personal del hotel." unless Current.user.hotel?
    end
end
