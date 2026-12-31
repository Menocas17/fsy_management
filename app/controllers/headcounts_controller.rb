class HeadcountsController < ApplicationController
  before_action :require_headcounts_enabled!
  before_action :require_jovenes_revealed!
  before_action :set_activity
  before_action :set_company, only: %i[edit update]

  def show
    return redirect_to agenda_path, alert: "El recuento general es de coordinación y de los coordinadores auxiliares." unless can_view_night_attendance?

    companies = Company.includes(:auxiliar_company)
    companies = companies.where(id: Current.user.participant.care_company_ids) unless can_view_general_night_attendance?
    @board = HeadcountBoard.new(@activity, companies)
  end

  def edit
  end

  def update
    return redirect_to headcount_company_path(@activity, @company), alert: "Este recuento no está abierto ahora." unless Headcount.open?(@activity)

    missing = params[:completa].present? ? [] : Array(params[:missing])
    if params[:completa].blank? && missing.empty?
      return redirect_to headcount_company_path(@activity, @company), alert: "Marca a quién falta."
    end

    count = Headcount.take!(@activity, @company, missing: missing, by: Current.user.participant&.full_name || "Administrador del sistema")
    record_audit!(category: :asistencia, action: "updated", target: @company, summary: audit_summary(count))
    return redirect_to agenda_activity_path(@activity), status: :see_other if turbo_frame_request?

    redirect_to headcount_company_path(@activity, @company), status: :see_other, notice: "Recuento enviado."
  end

  private
    # Con un 404 el recuento guardado sin señal se quedaría en el teléfono y detendría el envío del Conteo.
    def require_headcounts_enabled!
      redirect_to agenda_path, alert: "El recuento está desactivado." unless Headcount.enabled?
    end

    def set_activity
      @activity = Activity.where(headcount: true).find(params[:activity_id])
    end

    def set_company
      @company = Company.from_param(params[:company_id])
      redirect_to agenda_path, alert: "Este recuento no te toca." unless can_take_headcount?(@company)
    end

    def audit_summary(count)
      result = count.missing_ids.empty? ? "completa" : "faltan #{count.missing_ids.size}"
      "Pasó el recuento de #{@company.name} en «#{@activity.title}»: #{result}"
    end
end
