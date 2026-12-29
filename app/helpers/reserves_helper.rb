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
end
