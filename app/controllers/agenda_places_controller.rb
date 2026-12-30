class AgendaPlacesController < ApplicationController
  allow_jovenes only: %i[show]
  before_action :require_agenda_manager!, except: :show
  before_action :set_location, only: %i[edit update destroy]

  def index
    @locations = AgendaPlaces.locations
  end

  def show
    @activity = Activity.visible_to(Current.user.participant).find(params[:id])
    @spot = AgendaPlaces.for(@activity.location)
    return redirect_to(agenda_path(date: @activity.day, activity_id: @activity.id), alert: "Ese lugar todavía no está en el mapa.") unless @spot

    @map = HotelMap.current
    allow_offline_copy
  end

  def edit
    @map = HotelMap.current
    @spot = AgendaPlaces.for(@location[:name])
  end

  def update
    unless AgendaPlaces.locate(@location[:key], x: params[:x], y: params[:y], code: params[:referencia])
      return redirect_to(agenda_place_path(@location[:key], volver: params[:volver]), alert: "Toca un punto del mapa para poner el pin.")
    end

    record_audit!(category: :agenda, action: "updated", target: nil, summary: "Ubicó «#{@location[:name]}» en el mapa del hotel")
    redirect_to helpers.safe_return_to(agenda_places_path), status: :see_other, notice: "«#{@location[:name]}» ya está en el mapa."
  end

  def destroy
    if AgendaPlaces.remove(@location[:key])
      record_audit!(category: :agenda, action: "updated", target: nil, summary: "Quitó «#{@location[:name]}» del mapa del hotel")
    end
    redirect_to agenda_places_path, status: :see_other, notice: "«#{@location[:name]}» ya no está en el mapa."
  end

  private
    def set_location
      @location = AgendaPlaces.locations.find { |place| place[:key] == params[:key] }
      redirect_to agenda_places_path, alert: "Ninguna actividad usa ese lugar." unless @location
    end
end
