module BishopFormsHelper
  def bishop_joven_options(selected = nil)
    unanswered = @sent.select { |joven| @attendances[joven.id].nil? }
    groups = { "Faltan" => @missing, "Falta confirmar asistencia" => unanswered, (@link.asks_solo_asistencia? ? "Confirmados" : "Ya enviados") => @sent - unanswered, "No asistirán" => @not_coming }
    grouped_options_for_select(groups.compact_blank.transform_values { |jovenes| jovenes.map { |joven| bishop_joven_option(joven) } }, selected)
  end

  def bishop_missing_parts(joven_id)
    bishop_part_names(joven_id, BishopLink::MISSING_STATES)
  end

  def bishop_parts_summary(jovenes)
    coming = jovenes.reject { |joven| @attendances[joven.id] == "no_asistira" }
    BishopLink::JOVEN_PARTS.filter_map do |part, info|
      states = coming.filter_map { |joven| @parts[joven.id][part] }
      next if states.empty?

      missing = states.count { |state| state.in?(BishopLink::MISSING_STATES) }
      { part: part, label: info[:label], total: states.size, sent: states.size - missing, missing: missing }
    end
  end

  def bishop_joven_hint(joven_id)
    return if @link.asks_solo_asistencia?

    nothing = @needs_nothing[joven_id]
    case @statuses[joven_id]
    when :no_asistira then "Marcado como que no asistirá: no hace falta mandar nada suyo."
    when :reenviar
      "El equipo no pudo usar su #{bishop_part_names(joven_id, [ :reenviar ]).to_sentence} (foto borrosa o número que no coincide): manda otra foto clara."
    when :revision then "Ya lo mandaste. Si lo mandas de nuevo, este envío reemplaza al anterior."
    when :listo, :asistencia, :completo
      nothing ? "Ya tenemos todo lo suyo: no hace falta mandar nada." :
                "Ya está listo en su ficha. Si lo mandas de nuevo, el equipo lo vuelve a revisar y reemplaza lo anterior."
    end
  end

  private
    def bishop_part_names(joven_id, states)
      @parts.fetch(joven_id, {}).select { |_, state| state.in?(states) }.keys.map { |part| BishopLink::JOVEN_PARTS.fetch(part)[:short] }
    end

    def bishop_joven_chips(id)
      return if @link.asks_solo_asistencia? || @statuses[id] == :no_asistira

      parts = @parts[id].map { |part, state| { label: BishopLink::JOVEN_PARTS.fetch(part)[:chip], state: state } }
      parts << { label: "Asistencia", state: @attendances[id] ? :listo : :falta }
    end

    def bishop_held_parts(id)
      return unless @statuses[id].in?(BishopLink::MISSING_STATES)

      @parts[id].select { |_, state| state == :revision }.keys.map { |part| part.in?(%w[document portrait]) ? "identity" : part }.uniq.join(",").presence
    end

    def bishop_joven_option(joven)
      id = joven.id
      status = @statuses[id]
      note = bishop_joven_note(id)
      suffix = status == :falta ? nil : BishopLink::JOVEN_STATUS_LABELS.fetch(status).downcase
      flag = ->(value) { value ? "1" : "0" }
      [ [ joven.full_name, suffix, note ].compact.join(" · "), id,
        { data: { status: status, note: note&.upcase_first, hint: bishop_joven_hint(id), parts: bishop_joven_chips(id), held: bishop_held_parts(id), attendance: @attendances[id], nothing: flag.(@needs_nothing[id]),
                  document: flag.(@needs_document[id]), permits: @needs_permits[id].join(",") } } ]
    end

    def bishop_joven_note(id)
      return if @statuses[id].in?(%i[asistencia no_asistira])

      parts = bishop_missing_parts(id)
      parts << "asistencia" if @attendances[id].nil?
      "falta #{parts.to_sentence}" if parts.any?
    end
end
