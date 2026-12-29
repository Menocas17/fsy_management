module ReservesHelper
  FILTERS = %w[stake ward gender rol].freeze

  def active_reserve_filters
    active_participant_filters(staff: true).select { |filter| FILTERS.include?(filter[:key]) }
  end

  def reserve_places(participant)
    case participant.rol
    when "joven", "consejero" then [ "compañía", "cuarto" ]
    when "auxiliar", "consejero_asistente" then [ "compañía auxiliar", "cuarto" ]
    else [ "cuarto" ]
    end
  end

  def missing_places(participant)
    return reserve_places(participant) unless participant.joven?

    [ ("compañía" unless participant.company_id), ("cuarto" if participant.room.blank?) ].compact
  end

  def restore_detail(participant)
    if participant.not_coming? then "Sigue marcado como que no asistirá: no recupera su lugar hasta que cambie esa respuesta."
    elsif participant.joven? && participant.left_place.present?
      "Vuelve a su lugar (#{participant.left_place}); el cuarto, solo si todavía hay cama."
    else "Vuelve sin #{reserve_places(participant).join(" ni ")}."
    end
  end
end
