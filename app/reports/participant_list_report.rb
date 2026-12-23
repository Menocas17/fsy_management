# Lo que se ve en la lista de Jóvenes o de Staff, con sus filtros, para imprimir (botón «Imprimir» de la lista):
# las mismas columnas de la tabla, en orden alfabético y sin paginar. Los reportes fijos siguen en Reportes.
# Filtrando por cocina o salud se agrega lo que dice la ficha (la dieta o la información médica), que es lo que
# la cocina o enfermería necesita tener en papel; la información emocional nunca se imprime.
class ParticipantListReport < ApplicationReport
  self.page_layout = :landscape

  CARE_COLUMNS = { "diet" => "Dieta", "medical_information" => "Información médica" }.freeze

  # filters: las etiquetas de los filtros aplicados («Estaca Villa Flor», «Sin cuarto»…), para el subtítulo.
  # company_label: cómo se nombra la compañía a quien imprime (ParticipantsHelper#company_label_for).
  def initialize(participants, staff:, filters: [], care: nil, company_label: ->(person) { person.company&.name })
    @participants = participants.to_a
    @staff = staff
    @filters = filters
    @care = CARE_COLUMNS.key?(care.to_s) ? care.to_s : nil
    @company_label = company_label
  end

  def filename
    "#{@staff ? "staff" : "jovenes"}-#{Date.current.strftime('%Y-%m-%d')}.pdf"
  end

  private
    def title
      @staff ? "Lista del staff" : "Lista de jóvenes"
    end

    def subtitle
      count = "#{@participants.size} #{@participants.size == 1 ? 'persona' : 'personas'}"
      @filters.any? ? "#{count} · #{@filters.join(' · ')}" : count
    end

    def build(pdf)
      if @participants.empty?
        pdf.move_down 12
        pdf.text "No hay nadie con estos filtros.", color: SLATE
        return
      end

      table(pdf, headers, @participants.map { |person| row_for(person) }, widths: widths, align: { age_column => :center })
    end

    def headers
      [ "Nombre", "Estaca / Distrito", "Barrio / Rama", ("Rol" if @staff), "Edad", "Género", "Compañía", "Cuarto",
        (CARE_COLUMNS[@care] if @care) ].compact
    end

    def row_for(person)
      [
        person.full_name,
        blank(person.stake_name),
        blank(person.ward_name),
        (person.role_label if @staff),
        person.age.to_s,
        Participant::GENDER_LABELS.fetch(person.gender, "—"),
        blank(@company_label.call(person)),
        blank(person.room),
        (blank(person.public_send(@care)) if @care)
      ].compact
    end

    def age_column
      @staff ? 4 : 3
    end

    # Con la columna de cocina o salud el nombre cede ancho: el texto de la ficha es lo que más ocupa.
    def widths
      name = @care ? 150 : 190
      base = { 0 => name, age_column => 38, age_column + 1 => 56, age_column + 3 => 52 }
      @care ? base.merge(age_column + 4 => 190) : base
    end
end
