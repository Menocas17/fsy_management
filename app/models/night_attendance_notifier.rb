module NightAttendanceNotifier
  RECIPIENT_ROLES = %w[coordinador director].freeze

  module_function

  def correction(attendance, reason:, by:)
    absent = attendance.marks.select(&:ausente?).map { |mark| "#{mark.participant.full_name} (#{mark.reason_label})" }
    body = [ "#{by} modificó el conteo de #{attendance.label}.", "Motivo: #{reason}", "Ahora: #{attendance.tally}.",
             ("Ausentes: #{absent.join(', ')}" if absent.any?) ].compact.join("\n")

    Alert.create!(title: "Conteo modificado: #{attendance.label}".truncate(120), body: body,
                  audience: :por_roles, target_roles: RECIPIENT_ROLES, priority: :importante, source: :asistencia,
                  sender_name: "Conteo",
                  link_path: url_helpers.company_night_attendance_path(attendance.company, genero: attendance.gender))
  end

  # La marca y la alerta van en la misma transacción: si la alerta falla, el job puede reintentar.
  def nightly_check(night)
    key = "night_attendance_alerted:#{night.iso8601}"
    return if AppSetting[key].present?

    ActiveRecord::Base.transaction do
      AppSetting[key] = Time.current.iso8601
      alert_for(night)
    end
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def alert_for(night)
    report = issues(night)
    return if report.empty?

    send_report(night, report, audience: :por_roles, target_roles: RECIPIENT_ROLES)
    branch_staff = Membership.where(associable_type: "AuxiliarCompany", role: Membership::BRANCH_ROLES)
                             .joins(:participant).includes(participant: :user)
    general, own_branch = branch_staff.partition { |membership| membership.participant.user&.general_night_attendance_viewer? }
    send_report(night, report, audience: :personas, recipient_ids: general.map(&:participant_id))
    own_branch.group_by(&:associable_id).each do |branch_id, memberships|
      send_report(night, report.select { |line| line[:branch_id] == branch_id }, audience: :personas, recipient_ids: memberships.map(&:participant_id))
    end
  end

  def send_report(night, report, **recipients)
    return if report.empty? || recipients[:recipient_ids] == []

    pending = report.count { |line| line[:pending] }
    absent = report.sum { |line| line[:absent].size }
    title = [ (pluralize(pending, "lista sin pasar", "listas sin pasar") if pending.positive?),
              (pluralize(absent, "joven ausente", "jóvenes ausentes") if absent.positive?) ].compact.join(" y ")

    Alert.create!(title: "Conteo: #{title}".truncate(120), body: report.map { |line| line[:text] }.join("\n"),
                  **recipients, priority: :importante, source: :asistencia,
                  sender_name: "Conteo", link_path: url_helpers.night_attendances_path(noche: night.iso8601))
  end

  def issues(night)
    attendances = NightAttendance.where(night_on: night).includes(marks: :participant).index_by { |a| [ a.company_id, a.gender ] }
    expected = Participant.joven.where.not(company_id: nil).where.not(gender: nil)
                          .group(:company_id, :gender).pluck(:company_id, :gender, Arel.sql("array_agg(participants.id)"))
    companies = Company.where(id: expected.map(&:first)).index_by(&:id)

    expected.sort_by { |company_id, gender, _| [ companies[company_id].number.to_i, gender.to_s ] }.filter_map do |company_id, gender, ids|
      label = "#{companies[company_id].name} · #{NightAttendance.gender_label(gender).downcase}"
      attendance = attendances[[ company_id, gender ]]
      branch_id = companies[company_id].auxiliar_company_id
      next { text: "#{label}: sin pasar", pending: true, absent: [], branch_id: branch_id } if attendance.nil?

      missing = attendance.missing_ids(ids)
      next if missing.empty?

      unmarked = Participant.where(id: missing).index_by(&:id)
      names = missing.map do |id|
        mark = attendance.marks.find { |m| m.participant_id == id }
        mark ? "#{mark.participant.full_name} (#{mark.reason_label})" : "#{unmarked[id].full_name} (sin marcar)"
      end
      { text: "#{label}: #{names.join(', ')}", pending: false, absent: missing, branch_id: branch_id }
    end
  end

  def pluralize(count, singular, plural)
    "#{count} #{count == 1 ? singular : plural}"
  end

  def url_helpers
    Rails.application.routes.url_helpers
  end
end
