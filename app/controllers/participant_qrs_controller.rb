class ParticipantQrsController < ApplicationController
  allow_jovenes
  def show
    participant = Participant.find(params[:participant_id])
    return head(:forbidden) if joven_signed_in? && participant != Current.user.participant
    if participant != Current.user.participant &&
       (participant.joven? ? jovenes_hidden_here? : company_hidden_here? && Current.user.participant.consejero?)
      return head(:forbidden)
    end

    allow_offline_copy if participant == Current.user.participant
    render partial: "participants/qr_frame", locals: { participant: participant }
  end
end
