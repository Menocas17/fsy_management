class DocumentTrackingsController < ApplicationController
  before_action -> { deny_unless(Current.user.document_tracking_viewer?, dashboard_path, "No estás autorizado para ver el avance de los documentos") }
  before_action :set_stake, only: :show

  def index
    @mine = Current.user.followed_stakes
    @showing_mine = @mine.any? && (params[:vista] == "mias" || !Current.user.bishop_forms_manager?)
    stakes = @showing_mine ? @mine : Current.user.tracked_stakes
    @summaries = DocumentTracking.summaries(Participant.stakes.keys & stakes)
    @followers = StakeFollower.where(stake: stakes).includes(:participant).group_by(&:stake)
  end

  def show
    @wards = DocumentTracking.new(@stake).wards
    @summary = DocumentTracking.summaries([ @stake ]).first
    @followers = StakeFollower.where(stake: @stake).includes(:participant).sort_by { |follower| follower.participant.full_name }
    @candidates = StakeFollower.candidates.where.not(id: @followers.map(&:participant_id)) if Current.user.full_access?
  end

  private
    def set_stake
      @stake = params[:stake].to_s
      raise ActiveRecord::RecordNotFound unless Participant.stakes.key?(@stake)

      deny_unless(Current.user.tracked_stakes.include?(@stake), document_trackings_path, "Esa estaca no te toca")
    end
end
