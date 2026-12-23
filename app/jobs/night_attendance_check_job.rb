class NightAttendanceCheckJob < ApplicationJob
  queue_as :default

  def perform
    night = NightAttendance.current_night
    NightAttendanceNotifier.nightly_check(night) if NightAttendance.event_nights.include?(night)
  end
end
