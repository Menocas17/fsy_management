module DocumentNotifier
  module_function

  REMINDER_DAYS = 14
  CRITICAL_DAYS = 3
  SENDER = "Avance de documentos".freeze
  COMPLETE_WARDS_KEY = "documentos_barrios_completos".freeze
  LAST_REMINDER_KEY = "documentos_recordatorio_dia".freeze
  EVENING_FROM = 14

  def reminder_window?(today = Date.current)
    start = Rails.configuration.x.event_start_on
    (start - REMINDER_DAYS...start).cover?(today)
  end

  def send_reminder(now = Time.current)
    today = now.to_date
    return [] unless reminder_window?(today)

    morning = now.hour < EVENING_FROM
    turn = "#{today.iso8601} #{morning ? "mañana" : "noche"}"
    return [] if AppSetting[LAST_REMINDER_KEY] == turn

    AppSetting[LAST_REMINDER_KEY] = turn
    followers = StakeFollower.group(:stake).pluck(:stake, Arel.sql("array_agg(participant_id)")).to_h
    return [] if followers.empty?

    days_left = (Rails.configuration.x.event_start_on - today).to_i
    alerts = DocumentTracking.summaries(followers.keys).select { |summary| summary.pending.positive? }.map do |summary|
      Alert.create!(
        title: "Faltan documentos en #{Participant::STAKE_LABELS.fetch(summary.stake)}",
        body: "#{summary.pending} de #{summary.total} jóvenes todavía no tienen su identificación, formulario, autorización y asistencia confirmada. " \
              "#{days_left == 1 ? "Falta 1 día" : "Faltan #{days_left} días"} para el FSY.",
        audience: :personas, recipient_ids: followers[summary.stake], priority: days_left <= CRITICAL_DAYS ? :critica : :importante,
        source: :documentos, sender_name: SENDER, link_path: routes.document_tracking_path(summary.stake)
      )
    end
    email_reminder(alerts) if morning
    alerts
  end

  def email_reminder(alerts)
    User.where(participant_id: alerts.flat_map(&:recipient_ids)).find_each do |user|
      DocumentsMailer.reminder(user, alerts.select { |alert| alert.recipient_ids.include?(user.participant_id) }).deliver_later
    end
  end

  def ward_completions
    counts = DocumentTracking.ward_counts
    complete = counts.select { |_, (total, done)| total.positive? && done == total }.keys.map { |stake, ward| "#{stake}/#{ward}" }
    known = AppSetting[COMPLETE_WARDS_KEY]
    AppSetting[COMPLETE_WARDS_KEY] = complete.sort.join(",") unless known == complete.sort.join(",")
    return [] if known.nil?

    newly = complete - known.split(",")
    return [] if newly.empty?

    followers = StakeFollower.group(:stake).pluck(:stake, Arel.sql("array_agg(participant_id)")).to_h
    newly.filter_map do |key|
      stake, ward = key.split("/")
      next if followers[stake].blank?

      total = counts[[ stake, ward ]].first
      Alert.create!(
        title: "#{Participant.ward_label(ward)} completó sus documentos",
        body: "Los #{total} jóvenes de #{Participant.ward_label(ward)} (#{Participant::STAKE_LABELS.fetch(stake)}) ya tienen " \
              "identificación, formulario, autorización y asistencia confirmada.",
        audience: :personas, recipient_ids: followers[stake], priority: :informativa,
        source: :documentos, sender_name: SENDER, link_path: routes.document_tracking_path(stake)
      )
    end
  end

  def routes = Rails.application.routes.url_helpers
end
