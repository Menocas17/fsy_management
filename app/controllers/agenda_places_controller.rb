class AgendaPlacesController < ApplicationController
  allow_jovenes only: %i[show]
  before_action :require_agenda_manager!, only: %i[edit update]

  def show
    @activity = Activity.visible_to(Current.user.participant).find(params[:id])
    @place = AgendaPlaces.for(@activity.location)
    return redirect_to(agenda_path(date: @activity.day, activity_id: @activity.id), alert: "Ese lugar todavía no está en el mapa.") unless @place

    @map = HotelMap.current
    allow_offline_copy
  end

  def edit
    @locations = AgendaPlaces.locations
    @codes = AgendaPlaces.codes
    @places = HotelMap.current.places.group_by(&:kind)
  end

  def update
    changed = AgendaPlaces.update(params.fetch(:lugares, {}))
    if changed.any?
      record_audit!(category: :agenda, action: "updated", target: nil, summary: "Ubicó en el mapa del hotel: #{spanish_list(changed)}")
    end
    redirect_to helpers.safe_return_to(agenda_places_path), status: :see_other, notice: changed.any? ? "Lugares guardados." : "No hubo cambios que guardar."
  end
end
