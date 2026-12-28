class StakeFollowersController < ApplicationController
  before_action -> { deny_unless(Current.user.full_access?, document_trackings_path, "Solo la dirección y la coordinación asignan las estacas") }

  def create
    follower = StakeFollower.new(stake: params[:stake], participant: Participant.find_by(id: params[:participant_id]))
    if follower.save
      record_audit!(category: :participantes, action: "assigned_staff", target: follower.participant,
                    summary: "Asignó a #{follower.participant.full_name} a dar seguimiento a los documentos de #{stake_label(follower.stake)}")
      redirect_to document_tracking_path(follower.stake, anchor: "seguimiento"), notice: "#{follower.participant.full_name} ya da seguimiento a #{stake_label(follower.stake)}."
    else
      redirect_to document_tracking_path(params[:stake].presence_in(Participant.stakes.keys) || Participant.stakes.keys.first, anchor: "seguimiento"),
                  alert: follower.errors.full_messages.to_sentence
    end
  end

  def destroy
    follower = StakeFollower.find(params[:id])
    follower.destroy!
    record_audit!(category: :participantes, action: "removed_staff", target: follower.participant,
                  summary: "Quitó a #{follower.participant.full_name} del seguimiento de documentos de #{stake_label(follower.stake)}")
    redirect_to document_tracking_path(follower.stake, anchor: "seguimiento"), notice: "#{follower.participant.full_name} ya no da seguimiento a #{stake_label(follower.stake)}."
  end

  private
    def stake_label(stake)
      Participant::STAKE_LABELS.fetch(stake.to_s)
    end
end
