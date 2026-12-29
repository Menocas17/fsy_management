module HotelAccess
  extend ActiveSupport::Concern

  included do
    class_attribute :hotel_actions, instance_writer: false, default: [].freeze
    before_action :keep_hotel_in_its_area
  end

  class_methods do
    def allow_hotel(only: nil)
      self.hotel_actions = only ? only.map(&:to_s).freeze : :all
    end
  end

  private
    def keep_hotel_in_its_area
      return unless Current.user&.hotel?
      return if hotel_actions == :all || hotel_actions.include?(action_name)

      redirect_to hotel_agenda_path
    end
end
