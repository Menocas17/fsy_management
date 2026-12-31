class AgendaController < ApplicationController
  allow_jovenes only: %i[show activity day_details]
  allow_hotel only: %i[show activity]

  def show
    @view = params[:view].presence_in(%w[dia semana]) || (helpers.phone_hint? ? "dia" : "semana")
    @days = event_days
    @selected_day = (parse_date(params[:date]) || default_day).clamp(@days.first, @days.last)
    @previous_day = @selected_day - 1 if @selected_day > @days.first
    @next_day = @selected_day + 1 if @selected_day < @days.last
    @visible_days = @view == "semana" ? @days : [ @selected_day ]
    @agenda_version = event_activities.unscope(:order).pick(Arel.sql("COUNT(*)"), Arel.sql("MAX(updated_at)"))
    @my_leads = Current.user.company_hidden? ? [] : CompanyLeads.mine(Current.user.participant).pluck(:activity_id)
    @day_tasks = ActivityTask.for_day(@selected_day, Current.user.participant) if @view == "dia" && Current.user.activity_preparer?
    allow_offline_copy
  end

  def activity
    activity = Activity.visible_to(Current.user.participant).includes(responsibles: Participant::AVATAR_PRELOAD).find(params[:id])
    allow_offline_copy
    render partial: "agenda/details_frame", locals: { activity: activity }
  end

  def day_details
    @days = event_days
    activities = Activity.for_day(default_day).includes(responsibles: Participant::AVATAR_PRELOAD)
    render json: { pages: activities.to_h { |activity| [ agenda_activity_path(activity), details_html(activity) ] } }
  end

  helper_method :activities_by_day, :day_activities, :agenda_hours

  private
    def details_html(activity)
      render_to_string(partial: "agenda/details_frame", formats: :html, locals: { activity: activity })
    end

    def activities_by_day
      @activities_by_day ||= event_activities.group_by(&:day)
    end

    def day_activities
      activities_by_day.fetch(@selected_day, [])
    end

    def agenda_hours
      @agenda_hours ||= grid_hours
    end

    def event_activities
      Activity.between(@days.first, @days.last)
    end

    def event_days
      Activity.days_for(Current.user.participant).to_a
    end

    def default_day
      @days.include?(Date.current) ? Date.current : @days.first
    end

    def parse_date(value)
      Date.parse(value.to_s)
    rescue Date::Error
      nil
    end

    # Una actividad que termina a medianoche termina en la hora 24.
    def grid_hours
      times = activities_by_day.values.flatten.flat_map { |activity| [ activity.starts_at, activity.ends_at ] }
      first_hour = times.map(&:hour).min || 7
      last_hour = [ times.map { |time| time.hour.zero? ? 24 : time.hour + (time.min.positive? ? 1 : 0) }.max || 21, 24 ].min

      ([ first_hour, 7 ].min...[ last_hour, 21 ].max).to_a
    end
end
