class ApplicationMailer < ActionMailer::Base
  default from: -> { %("#{Rails.configuration.x.event_name}" <#{Rails.configuration.x.mailer_from || "no-responder@example.com"}>) }
  layout "mailer"

  before_action :attach_mark

  private
    def attach_mark
      attachments.inline["fsy-mark.png"] = Rails.root.join("app/assets/images/fsy-mark.png").binread
    end
end
