module PageVisitTracking
  extend ActiveSupport::Concern

  included do
    after_action :record_page_visit
  end

  private
    def record_page_visit
      user = Current.real_user
      return if user.nil? || user.superadmin? || !trackable_page_view?

      PageVisit.record(request: request, user: user, path: request.fullpath, title: page_title_from_body,
                       participant: visited_participant)
    end

    def trackable_page_view?
      request.get? && response.status == 200 && response.media_type == "text/html" &&
        !turbo_frame_request? && !prefetch_request? &&
        request.headers["X-Fsy-Warm"].blank?
    end

    # Una precarga al pasar el cursor no es visita; si después hay clic, la avisa el navegador (page_visits#create).
    def prefetch_request?
      request.headers["X-Sec-Purpose"].to_s.include?("prefetch")
    end

    def page_title_from_body
      title = response.body.to_s[0, 6_000][%r{<title>(.*?)</title>}m, 1]
      title && CGI.unescapeHTML(title)
    end

    def visited_participant
      participant = instance_variable_get(:@participant)
      participant if participant.is_a?(Participant) && participant.persisted?
    end
end
