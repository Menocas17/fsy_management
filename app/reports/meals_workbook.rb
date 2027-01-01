require "caxlsx"

class MealsWorkbook
  CONTENT_TYPE = ExpensesWorkbook::CONTENT_TYPE

  def initialize(figures = MealFigures.new)
    @figures = figures
  end

  def filename
    "comidas-#{Date.current.strftime('%Y-%m-%d')}.xlsx"
  end

  def render
    package = Axlsx::Package.new
    book = package.workbook
    header = book.styles.add_style(b: true, bg_color: "E9EDF3", border: { style: :thin, color: "D8DCE3" })
    bold = book.styles.add_style(b: true)
    date = book.styles.add_style(format_code: "dd/mm/yyyy", alignment: { horizontal: :left })
    types = [ :date, :string, :string, :string, *[ :integer ] * MealFigures::NUMBERS.size, :string, :string ]

    book.add_worksheet(name: "Comidas", page_setup: { orientation: :landscape, fit_to_width: 1, fit_to_height: 0 }) do |sheet|
      sheet.add_row MealFigures::HEADERS, style: header
      @figures.rows.each { |row| sheet.add_row row, types: types, style: [ date ], escape_formulas: true }
      sheet.auto_filter = "A1:K#{@figures.rows.size + 1}"
      sheet.add_row @figures.totals, style: bold if @figures.totals
      sheet.sheet_view.pane { |pane| pane.top_left_cell = "A2"; pane.state = :frozen; pane.y_split = 1 }
      sheet.column_widths 13, 60, 22, 16, 11, 12, 12, 11, 13, 14, 40
    end
    package.to_stream.read
  end
end
