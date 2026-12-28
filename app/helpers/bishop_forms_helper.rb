module BishopFormsHelper
  def bishop_joven_options(selected = nil)
    unanswered = @sent.select { |joven| @attendances[joven.id].nil? }
    groups = { "Faltan" => @missing, "Falta confirmar asistencia" => unanswered, (@link.asks_solo_asistencia? ? "Confirmados" : "Ya enviados") => @sent - unanswered, "No asistirán" => @not_coming }
    grouped_options_for_select(groups.compact_blank.transform_values { |jovenes| jovenes.map { |joven| bishop_joven_option(joven) } }, selected)
  end

  def bishop_joven_hint(joven_id)
    return if @link.asks_solo_asistencia?

    nothing = @needs_nothing[joven_id]
    case @statuses[joven_id]
    when :no_asistira then "Marcado como que no asistirá: no hace falta mandar nada suyo."
    when :reenviar then "El equipo no pudo usar lo que llegó (foto borrosa o número que no coincide): manda otra foto clara."
    when :revision then "Ya lo mandaste. Si lo mandas de nuevo, este envío reemplaza al anterior."
    when :listo, :asistencia, :completo
      nothing ? "Ya tenemos todo lo suyo: no hace falta mandar nada." :
                "Ya está listo en su ficha. Si lo mandas de nuevo, el equipo lo vuelve a revisar y reemplaza lo anterior."
    end
  end

  private
    def bishop_joven_option(joven)
      id = joven.id
      status = @statuses[id]
      note = bishop_joven_note(id)
      suffix = status == :falta ? nil : BishopLink::JOVEN_STATUS_LABELS.fetch(status).downcase
      flag = ->(value) { value ? "1" : "0" }
      [ [ joven.full_name, suffix, note ].compact.join(" · "), id,
        { data: { status: status, note: note&.upcase_first, hint: bishop_joven_hint(id), attendance: @attendances[id], nothing: flag.(@needs_nothing[id]),
                  document: flag.(@needs_document[id]), permits: @needs_permits[id].join(",") } } ]
    end

    def bishop_joven_note(id)
      return if @statuses[id].in?(%i[asistencia no_asistira])

      parts = @statuses[id].in?(%i[falta reenviar]) ? @missing_parts[id].dup : []
      parts << "asistencia" if @attendances[id].nil?
      "falta #{parts.to_sentence}" if parts.any?
    end
end
