class WardCompletionJob < ApplicationJob
  queue_as :default

  def perform
    DocumentNotifier.ward_completions
  end
end
