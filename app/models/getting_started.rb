class GettingStarted
  STEPS = %i[install push video].freeze

  def self.for(user, viewing_as: false)
    return if viewing_as || user.participant.nil? || user.getting_started_hidden_at || Date.current > Rails.configuration.x.agenda_end_on

    new(user).then { |getting_started| getting_started unless getting_started.complete? }
  end

  def initialize(user)
    @user = user
  end

  def steps
    @steps ||= STEPS.select { |step| step != :video || VideoTutorial.for_user(@user).where(install_platform: nil).exists? }
                    .index_with { |step| done?(step) }
  end

  def done_count
    steps.count { |_, done| done }
  end

  def complete?
    steps.values.all?
  end

  private
    def done?(step)
      case step
      when :install then @user.app_installed_at.present?
      when :push then @user.push_subscriptions.exists?
      when :video then @user.video_tutorial_seen_at.present?
      end
    end
end
