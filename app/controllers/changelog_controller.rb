class ChangelogController < ApplicationController
  allow_jovenes
  def index
    @entries = ChangelogEntry.visible_to(Current.user.participant)
  end
end
