class MealsReport < ApplicationReport
  filename_stem "comidas"
  self.page_layout = :landscape

  WIDTHS = { 0 => 84, 1 => 128, 2 => 94, 3 => 78, 4 => 54, 5 => 59, 6 => 59, 7 => 56, 8 => 46, 9 => 50 }.freeze

  def initialize(figures = MealFigures.new)
    @figures = figures
  end

  private
    def title = "Reporte de comidas"
    def subtitle = "Platos esperados, preparados, entregados y sobrantes"

    def build(pdf)
      rows = @figures.rows.map { |day, *cells| [ SpanishDates.long(day), *cells ].map { |cell| blank(cell.to_s) } }
      if (label, *totals = @figures.totals&.compact)
        rows << [ "Total", label.delete_prefix("Total "), "", "", *totals.map(&:to_s), "", "" ]
      end
      table(pdf, MealFigures::HEADERS, rows, widths: WIDTHS, align: MealFigures::NUMBERS.to_h { |column| [ column, :right ] })
    end
end
