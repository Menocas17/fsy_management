module ReservesHelper
  ROLE_GROUPS = {
    "joven" => "Jóvenes", "consejero" => "Consejeros", "consejero_asistente" => "Consejeros asistentes",
    "auxiliar" => "Coordinadores auxiliares", "logistica" => "Logística", "director_logistica" => "Directores de logística",
    "coordinador" => "Coordinadores", "director" => "Directores"
  }.freeze

  def reserve_role_tabs(counts, current)
    [ { text: "Todos · #{counts.values.sum}", href: reserves_path, active: current.nil? } ] +
      ROLE_GROUPS.select { |role, _| counts.key?(role) }.map do |role, title|
        { text: "#{title} · #{counts[role]}", href: reserves_path(rol: role), active: current == role }
      end
  end

  def reserve_sections(participants)
    groups = participants.group_by(&:rol)
    ROLE_GROUPS.filter_map { |role, title| [ role, title, groups[role] ] if groups[role] }
  end

  def reserve_places(participant)
    case participant.rol
    when "joven", "consejero" then [ "compañía", "cuarto" ]
    when "auxiliar", "consejero_asistente" then [ "compañía auxiliar", "cuarto" ]
    else [ "cuarto" ]
    end
  end
end
