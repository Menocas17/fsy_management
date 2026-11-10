# Los obispos de los consejeros y qué consejeros tiene cada uno, para escribirles o pedirles una recomendación.
# Solo consejeros fuera de la reserva (el default_scope ya los deja fuera). El nombre del obispo es texto libre
# (contact_info.bishop_name): «Obispo Pérez» y «obispo  perez» son el mismo, agrupados sin tildes ni mayúsculas,
# y se muestra la forma más escrita. Los consejeros sin obispo van al final, para completarlos.
class BishopsReport < ApplicationReport
  filename_stem "obispos"

  private
    def title
      "Obispos de los consejeros"
    end

    def subtitle
      "#{groups.size} #{groups.size == 1 ? 'obispo' : 'obispos'} · #{counselors.size} consejeros"
    end

    def build(pdf)
      if groups.empty? && without_bishop.empty?
        table(pdf, headers, [])
        return
      end

      groups.each_with_index do |group, index|
        pdf.move_down 8 unless index.zero?
        keep_heading_with_table(pdf, group[:counselors].size)
        section_title(pdf, [ group[:name], group[:email] ].compact.join(" · "))
        table(pdf, headers, rows(group[:counselors]), widths: widths)
      end

      return if without_bishop.empty?

      pdf.move_down 8 if groups.any?
      keep_heading_with_table(pdf, without_bishop.size)
      section_title(pdf, "Sin obispo registrado · #{without_bishop.size}")
      table(pdf, headers, rows(without_bishop), widths: widths)
    end

    # El nombre del obispo no queda solo al pie de una página: si no caben él, el encabezado y dos filas
    # (o el grupo entero, si es más corto), el grupo empieza en la siguiente.
    def keep_heading_with_table(pdf, rows)
      needed = 20 + 24 + 25 * [ rows, 2 ].min
      pdf.start_new_page if pdf.cursor < needed
    end

    def headers
      [ "Consejero", "Compañía", "Barrio", "Estaca", "Teléfono" ]
    end

    # Fijos: todas las tablas del documento quedan con las columnas alineadas.
    def widths
      { 1 => 70, 2 => 140, 3 => 90, 4 => 70 }
    end

    def rows(people)
      people.map do |person|
        [ person.full_name, blank(person.company&.name), blank(person.ward_name), blank(person.stake_name),
          blank(person.phone_number) ]
      end
    end

    def counselors
      @counselors ||= Participant.consejero.includes(:company).sort_by { |person| ImportRowEvaluator.normalize(person.full_name) }
    end

    # [{ name:, email:, counselors: }], ordenados por el nombre del obispo.
    def groups
      @groups ||= counselors.select { |person| person.bishop_name.present? }
                            .group_by { |person| ImportRowEvaluator.normalize(person.bishop_name) }
                            .map { |key, people| { key: key, name: most_written(people.map { _1.bishop_name.squish }),
                                                   email: most_written(people.filter_map { _1.bishop_email.presence&.strip }),
                                                   counselors: people } }
                            .sort_by { |group| group[:key] }
    end

    def without_bishop
      @without_bishop ||= counselors.select { |person| person.bishop_name.blank? }
    end

    def most_written(values)
      values.tally.max_by { |value, count| [ count, value ] }&.first
    end
end
