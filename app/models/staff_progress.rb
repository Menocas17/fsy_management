class StaffProgress
  def self.groups(present_ids, labels: Training::ROLE_GROUPS.keys)
    roles = labels.flat_map { |label| Training::ROLE_GROUPS.fetch(label) }
    people = Training.expected.where(rol: roles).order(:first_name, :last_name).select(:id, :first_name, :last_name, :rol).to_a

    labels.filter_map do |label|
      group = people.select { |person| Training::ROLE_GROUPS.fetch(label).include?(person.rol) }
      next if group.empty?

      attended = group.count { |person| present_ids.include?(person.id) }
      { label: label, attended: attended, expected: group.size, percent: (attended * 100.0 / group.size).floor,
        missing: group.reject { |person| present_ids.include?(person.id) }.map(&:full_name) }
    end
  end

  def self.staff_arrival
    groups(Checkin.joins(:participant).merge(Participant.staff).pluck(:participant_id).to_set)
  end
end
