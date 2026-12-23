# frozen_string_literal: true

class StakeSpanComponent < ViewComponent::Base
  def initialize(stake:, name: nil)
    @stake = stake
    @name = name || (Participant.stake_short_name(stake) if stake)
  end

  def stake_color
    ChartsHelper.chip(ChartsHelper::STAKE_CATEGORY[@stake])
  end
end
