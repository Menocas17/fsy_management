class RoomsReport < ApplicationReport
  filename_stem "cuartos"

  private
    def title
      "Distribución de cuartos"
    end

    def subtitle
      "#{rooms.size} #{rooms.size == 1 ? 'cuarto' : 'cuartos'} · #{rooms.sum { |_, people| people.size }} personas"
    end

    def build(pdf)
      holds = BedHold.includes(:room).ordered.group_by { |hold| hold.room.number }
      listed = rooms.to_h
      area = Room.purpose_matrimonio_area.pluck(:number)
      rows = (listed.keys | area | holds.keys).sort_by { |room| [ room.to_i, room ] }.map do |room|
        people = listed.fetch(room, [])
        names = people.map(&:full_name) + holds.fetch(room, []).map { |hold| "#{hold.label}#{" (apartada)" unless area.include?(room)}" }.uniq
        [
          room,
          people.any? ? people.size.to_s : "—",
          names.join(", ").presence || Room::PURPOSE_LABELS["matrimonio_area"],
          people.filter_map { |person| person.company&.name }.uniq.join(", ").presence || "—"
        ]
      end

      table(pdf, [ "Cuarto", "Personas", "Ocupantes", "Compañía" ], rows,
            widths: { 0 => 70, 1 => 55, 3 => 120 }, align: { 1 => :center })

      unassigned = Participant.coming.where(room: [ nil, "" ]).order(:first_name, :last_name).to_a
      return if unassigned.empty?

      pdf.move_down 6
      section_title(pdf, "Sin cuarto asignado · #{unassigned.size}")
      table(pdf, [ "Nombre", "Rol", "Compañía" ],
            unassigned.map { |person| [ person.full_name, person.role_label, blank(person.company&.name) ] },
            widths: { 1 => 110, 2 => 150 })
    end

    def rooms
      @rooms ||= Participant.includes(:company).where.not(room: [ nil, "" ])
                            .order(:first_name, :last_name)
                            .group_by(&:room)
                            .sort_by { |room, _| [ room.to_i, room ] }
    end
end
