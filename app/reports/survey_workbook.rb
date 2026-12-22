require "caxlsx"

# Las respuestas de una encuesta en Excel: una fila por persona, una columna por pregunta. Los números van como
# números y las fechas como fechas, para poder filtrar y sumar.
class SurveyWorkbook
  CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet".freeze

  def initialize(survey)
    @survey = survey
  end

  def filename
    "encuesta-#{@survey.title.parameterize.first(60)}-#{Date.current.strftime('%Y-%m-%d')}.xlsx"
  end

  def render
    package = Axlsx::Package.new
    book = package.workbook
    bold = book.styles.add_style(b: true)
    date = book.styles.add_style(format_code: "dd/mm/yyyy")
    fields = @survey.fields

    book.add_worksheet(name: "Respuestas") do |sheet|
      sheet.add_row [ "Nombre", "Rol", "Respondió el", *fields.map { |field| field["label"] } ], style: bold
      @survey.responses.includes(:participant, uploads_attachments: :blob).order(:created_at).each do |response|
        values = fields.map { |field| cell_value(response, field) }
        styles = [ nil, nil, date, *fields.map { |field| date if field["type"] == "date" } ]
        sheet.add_row [ response.participant.full_name, Participant.role_label(response.participant.rol),
                        response.created_at.to_date, *values ], style: styles
      end
      sheet.column_widths 30, 18, 14, *fields.map { 24 }
    end
    package.to_stream.read
  end

  private
    def cell_value(response, field)
      value = response.answer(field)
      case field["type"]
      when "number" then value.is_a?(Numeric) ? value : value.to_s
      when "date" then (Date.iso8601(value) rescue value)
      else response.display_value(field).to_s
      end
    end
end
