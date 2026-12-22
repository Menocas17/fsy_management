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

    def keep_heading_with_table(pdf, rows)
      needed = 20 + 24 + 25 * [ rows, 2 ].min
      pdf.start_new_page if pdf.cursor < needed
    end

    def headers
      [ "Consejero", "Compañía", "Barrio", "Estaca", "Teléfono" ]
    end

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

    def groups
      @groups ||= BishopDirectory.new(counselors).groups.map do |group|
        { name: group.name, email: group.email, counselors: group.people }
      end
    end

    def without_bishop
      @without_bishop ||= counselors.select { |person| PlaceName.bishop_name(person.bishop_name).blank? }
    end
end
