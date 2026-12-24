module StakeWardFilter
  extend ActiveSupport::Concern

  included do
    helper_method :filter_stake, :filter_ward, :stake_ward_params
  end

  private
    def filter_stake
      params[:stake].presence_in(Participant.stakes.keys)
    end

    def filter_ward
      ward = params[:ward].presence_in(Participant.wards.keys)
      ward if ward && filter_stake && Participant::WARDS_BY_STAKE[filter_stake]&.include?(ward)
    end

    def stake_ward_params
      { stake: filter_stake, ward: filter_ward }.compact
    end
end
