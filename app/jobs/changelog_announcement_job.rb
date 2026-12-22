class ChangelogAnnouncementJob < ApplicationJob
  queue_as :default

  DELAY = 3.minutes

  def perform
    ChangelogEntry.announce_pending!
  end
end
