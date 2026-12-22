module JovenAccess
  extend ActiveSupport::Concern

  NOTICE = "Esa parte de la app es para el staff.".freeze

  included do
    class_attribute :joven_actions, instance_writer: false, default: [].freeze
    before_action :keep_jovenes_in_their_area
  end

  class_methods do
    def allow_jovenes(only: nil)
      self.joven_actions = only ? only.map(&:to_s).freeze : :all
    end
  end

  private
    def joven_signed_in?
      Current.user&.participant&.joven? || false
    end

    def keep_jovenes_in_their_area
      return unless joven_signed_in?
      return if joven_actions == :all || joven_actions.include?(action_name)

      redirect_to dashboard_path, alert: NOTICE
    end
end
