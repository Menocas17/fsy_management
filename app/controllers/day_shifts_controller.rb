class DayShiftsController < ApplicationController
  before_action :require_agenda_manager!
  before_action :set_shift

  def show
  end

  def create
    return redirect_to(agenda_path, alert: "Esa actividad ya terminó.") unless @shift

    alert = @shift.apply!(digest: params[:huella], user: Current.user, reason: params[:motivo].to_s.first(200))
    record_audit!(category: :agenda, action: "updated", target: @shift.from, summary: @shift.summary)
    redirect_to agenda_path(date: @shift.day, view: "dia"), status: :see_other,
                notice: "Horario corrido #{@shift.minutes} minutos. Se envió una sola alerta a #{alert.audience_label.downcase}."
  rescue DayShift::Stale
    redirect_to day_shift_path(desde: @shift.from.id, minutos: @shift.minutes, sentido: @shift.direction, fijas: @shift.fixed_ids), status: :see_other,
                alert: "El horario cambió mientras lo revisabas. Míralo otra vez antes de correrlo."
  end

  private
    def set_shift
      chosen = Activity.find_by(id: params[:desde]) if params[:desde].present?
      @day = chosen&.day || requested_day
      @activities = DayShift.candidates(@day).to_a
      from = @activities.find { |activity| activity.id == chosen&.id }
      from ||= @activities.first if action_name == "show"
      return unless from

      @shift = DayShift.new(from: from, minutes: params[:minutos], direction: params[:sentido], fixed_ids: params[:fijas])
    end

    def requested_day
      day = Date.iso8601(params[:date].to_s)
      Activity.event_days.cover?(day) ? day : default_day
    rescue Date::Error
      default_day
    end

    def default_day
      Date.current.clamp(Activity.event_days.first, Activity.event_days.last)
    end
end
