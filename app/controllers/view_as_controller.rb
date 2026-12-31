class ViewAsController < ApplicationController
  allow_jovenes
  allow_hotel
  before_action :require_view_as_allowed
  skip_before_action :block_writes_while_viewing_as

  def create
    if params[:hotel].present?
      session[:view_as_participant_id] = HOTEL
      return redirect_to(agenda_path, notice: "Ahora ves la app como el personal del hotel.")
    end

    participant = if params[:participant_id].present?
      Participant.where.not(rol: :joven).find_by(id: params[:participant_id])
    elsif Participant::VIEW_AS_ROLES.include?(params[:rol])
      Participant.view_as_sample(params[:rol])
    end
    return redirect_back_or_to(dashboard_path, alert: "No hay ninguna ficha con ese rol para ver la app como ella.") unless participant
    if participant.user&.superadmin? && !Current.real_user.superadmin?
      return redirect_back_or_to(dashboard_path, alert: "No puedes ver la app como la cuenta del superadmin.")
    end

    session[:view_as_participant_id] = participant.id
    redirect_to dashboard_path, notice: "Ahora ves la app como #{participant.full_name} (#{participant.role_label})."
  end

  def destroy
    session.delete(:view_as_participant_id)
    redirect_to dashboard_path, notice: "Volviste a tu vista."
  end

  private
    def require_view_as_allowed
      redirect_to dashboard_path, alert: "Solo el superadmin puede ver la app como otra persona." unless Current.real_user&.view_as_allowed?
    end
end
