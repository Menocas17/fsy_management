class PageVisitCleanupJob < ApplicationJob
  def perform
    PageVisit.expired.in_batches(of: 5_000).delete_all
  end
end
