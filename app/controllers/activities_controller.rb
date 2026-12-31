class ActivitiesController < ApplicationController
  before_action :require_agenda_manager!
  before_action :set_activity, only: %i[edit update destroy]

  FIELD_LABELS = {
    "title" => "título", "category" => "tipo", "starts_at" => "hora de inicio", "ends_at" => "hora de fin",
    "location" => "lugar", "description" => "descripción", "audience" => "destinatarios",
    "logistics_notes" => "notas de logística", "counselors_notes" => "notas de consejeros", "youth_notes" => "notas de jóvenes",
    "hotel_notes" => "necesidades del hotel"
  }.freeze

  def new
    @activity = Activity.new(date: params[:date] || Date.current.to_s, start_time: "08:00", end_time: "09:00",
                             category: :actividad, audience: :todos)
  end

  def create
    @activity = Activity.new(activity_params)

    if @activity.save
      Alert.announce(@activity, action: :created, user: Current.user)
      record_audit!(category: :agenda, action: "created", target: @activity,
                    summary: "Agregó «#{@activity.title}» a la agenda")
      back_to_agenda "Actividad creada. Se envió la alerta a #{@activity.audience_label.downcase}."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @activity.date = @activity.starts_at.to_date.to_s
    @activity.start_time = @activity.starts_at.strftime("%H:%M")
    @activity.end_time = @activity.ends_at.strftime("%H:%M")
  end

  def update
    if @activity.update(activity_params)
      fields = changed_field_labels(@activity, FIELD_LABELS)
      if fields.any?
        announced = fields - [ FIELD_LABELS["hotel_notes"] ]
        Alert.announce(@activity, action: :updated, user: Current.user, detail: "Cambió #{spanish_list(announced)}.") if announced.any?
        record_audit!(category: :agenda, action: "updated", target: @activity,
                      summary: "Actualizó #{spanish_list(fields)} de «#{@activity.title}»")
      elsif @activity.tasks_replaced?
        record_audit!(category: :agenda, action: "updated", target: @activity,
                      summary: "Actualizó la lista de preparación de «#{@activity.title}»")
      elsif @activity.saved_change_to_company_lead?
        record_audit!(category: :agenda, action: "updated", target: @activity,
                      summary: "Cambió quién dirige «#{@activity.title}» en cada compañía")
      elsif @activity.saved_change_to_headcount?
        record_audit!(category: :agenda, action: "updated", target: @activity,
                      summary: "#{@activity.headcount? ? "Pidió" : "Quitó"} el recuento de «#{@activity.title}»")
      elsif @activity.saved_change_to_staff_only_meal?
        record_audit!(category: :agenda, action: "updated", target: @activity,
                      summary: "Cambió quién come en «#{@activity.title}»: #{@activity.staff_only_meal? ? "solo el staff" : "staff y jóvenes"}")
      end
      back_to_agenda notice_for(fields, announced)
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    day = @activity.day
    Alert.announce(@activity, action: :cancelled, user: Current.user)
    record_audit!(category: :agenda, action: "destroyed", target: @activity,
                  summary: "Quitó «#{@activity.title}» de la agenda")
    @activity.destroy

    redirect_to agenda_path(date: day), status: :see_other, notice: "Actividad eliminada. Se avisó a los participantes."
  end

  private
    def set_activity
      @activity = Activity.find(params[:id])
    end

    # Desde la ventana del calendario: seguir la redirección dentro del marco gastaría el aviso antes de mostrarlo.
    def back_to_agenda(notice)
      url = agenda_path(date: @activity.day, activity_id: @activity.id)
      return redirect_to(url, notice: notice) unless turbo_frame_request?

      flash[:notice] = notice
      head :no_content, location: url
    end

    def notice_for(fields, announced)
      return "Actividad actualizada. Se envió la alerta del cambio." if fields.any? && announced.any?
      return "Se guardaron las necesidades del hotel." if fields.any?

      quiet_change = @activity.tasks_replaced? || %w[company_lead headcount staff_only_meal].any? { |field| @activity.saved_change_to_attribute?(field) }
      quiet_change ? "Cambios guardados, sin enviar alerta." : "No hubo cambios que avisar."
    end

    def activity_params
      params.expect(activity: [ :title, :category, :date, :start_time, :end_time, :location, :description,
                                :audience, :logistics_notes, :counselors_notes, :youth_notes, :hotel_notes, :task_lines, :company_lead, :headcount, :staff_only_meal,
                                { target_roles: [], responsible_ids: [] } ])
    end
end
