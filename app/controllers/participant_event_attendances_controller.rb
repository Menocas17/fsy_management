class ParticipantEventAttendancesController < ApplicationController
  before_action :set_participant
  before_action -> { deny_unless(can_edit_identity_photo?(@participant), participant_path(@participant), "No estás autorizado para confirmar su asistencia") }

  def update
    answer = params[:asistencia].presence
    if answer && !Participant.event_attendances.key?(answer)
      return redirect_to(participant_path(@participant, anchor: "permisos"), alert: "Elige si asistirá o no.")
    end

    if answer == "no_asistira" && @participant.arrived?
      return redirect_to(participant_path(@participant, anchor: "permisos"),
                         alert: "#{@participant.full_name} ya registró su llegada. Si fue un error, anúlala en Registro.")
    end

    if @participant.answer_event_attendance!(answer, by: Current.real_user&.participant&.full_name || "Administrador del sistema")
      record_audit!(category: :participantes, action: "updated", target: @participant, summary: @participant.event_attendance_summary)
    end
    redirect_to participant_path(@participant, anchor: @participant.not_coming? ? "no-asistira" : "permisos"), notice: answer ? "Asistencia guardada." : "Asistencia sin confirmar."
  end

  private
    def set_participant
      @participant = Participant.jovenes.find(params[:participant_id])
    end
end
