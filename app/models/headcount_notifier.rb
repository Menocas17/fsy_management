module HeadcountNotifier
  module_function

  def missing(count, jovenes)
    recipients = Membership.where(associable_type: "AuxiliarCompany", associable_id: count.company.auxiliar_company_id, role: Membership::BRANCH_ROLES)
                           .joins(:participant).pluck(:participant_id)
    recipients_or_coordination = recipients.any? ? { audience: :personas, recipient_ids: recipients } : { audience: :por_roles, target_roles: %w[coordinador] }

    Alert.create!(title: "#{jovenes.one? ? "Falta 1 joven" : "Faltan #{jovenes.size} jóvenes"} de #{count.company.name}".truncate(120),
                  body: "#{jovenes.map(&:full_name).to_sentence}. Recuento de «#{count.activity.title}», por #{count.taken_by_name}.",
                  **recipients_or_coordination, priority: :importante, source: :asistencia, sender_name: "Recuento",
                  link_path: Rails.application.routes.url_helpers.headcount_path(count.activity))
  end
end
