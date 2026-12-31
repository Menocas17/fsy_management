class MealDietsReport < ApplicationReport
  filename_stem "dietas"

  def initialize(diets)
    @diets = diets
  end

  private
    def title = "Dietas especiales"
    def subtitle = "#{@diets.rows.size} #{@diets.rows.size == 1 ? "persona" : "personas"}"

    def build(pdf)
      return table(pdf, headers, []) if @diets.rows.empty?

      @diets.by_hall.each do |hall, rows|
        section_title(pdf, "#{hall || "Sin salón asignado"} · #{rows.size}")
        table(pdf, headers, rows.map { |row| [ row.participant.full_name, row.group, row.participant.diet ] }, widths: { 0 => 160, 1 => 110 })
        pdf.move_down 8
      end
    end

    def headers = [ "Nombre", "Compañía o área", "Dieta" ]
end
