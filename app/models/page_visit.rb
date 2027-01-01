class PageVisit < ApplicationRecord
  KEEP_FOR = 60.days
  PERIODS = AuditLog::PERIODS

  belongs_to :user, optional: true
  belongs_to :participant, optional: true

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :expired, -> { where(created_at: ...KEEP_FOR.ago) }
  scope :in_period, ->(period) {
    today = Time.zone.today
    case period
    when "hoy" then where(created_at: today.all_day)
    when "ayer" then where(created_at: today.yesterday.all_day)
    when "semana" then where(created_at: (today - 6).beginning_of_day..)
    when "mes" then where(created_at: (today - 29).beginning_of_day..)
    end
  }
  scope :search, ->(query) {
    next if query.blank?

    plain = ->(column) { "translate(lower(coalesce(#{column}, '')), '#{AuditLog::ACCENTS[0]}', '#{AuditLog::ACCENTS[1]}')" }
    term = "%#{sanitize_sql_like(I18n.transliterate(query.strip).downcase)}%"
    where(%w[actor_name title path].map { |column| "#{plain.(column)} LIKE :q" }.join(" OR "), q: term)
  }

  def self.record(request:, user:, path:, title:, participant: nil)
    attributes = { user_id: user.id, actor_name: user.participant&.full_name || user.hotel_name || user.email_address,
                   participant_id: participant&.id, title: title.to_s.squish.first(200).presence,
                   path: path.first(500), ip_address: request.remote_ip,
                   user_agent: request.user_agent.to_s.first(500), created_at: Time.current }
    after_response(request) { insert(attributes) }
  end

  # Puma corre esto con la página ya enviada: anotar la visita no le suma la ida a la base a quien la abrió.
  def self.after_response(request, &block)
    finished = request.env["rack.response_finished"]
    finished ? finished << ->(*) { save_quietly(&block) } : save_quietly(&block)
  end

  def self.save_quietly
    yield
  rescue ActiveRecord::ActiveRecordError => error
    Rails.logger.warn("No se anotó la visita: #{error.message}")
  end

  def self.participant_for_path(path)
    route = Rails.application.routes.recognize_path(path.split("?").first)
    id = route[:participant_id] || (route[:id] if route[:controller] == "participants")
    Participant.find_by(id: id) if id.to_s.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
  rescue ActionController::RoutingError
    nil
  end

  def device_label
    DeviceLabel.for(user_agent)
  end
end
