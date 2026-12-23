require "prawn"
require "prawn/table"
require "rqrcode"

class ApplicationReport
  FONT_DIR = Rails.root.join("vendor/fonts")
  FONT_FAMILY = {
    normal: FONT_DIR.join("Onest-Regular.ttf").to_s,
    italic: FONT_DIR.join("Onest-Regular.ttf").to_s,
    bold: FONT_DIR.join("Onest-Bold.ttf").to_s,
    bold_italic: FONT_DIR.join("Onest-Bold.ttf").to_s
  }.freeze

  EVENT = "#{Rails.configuration.x.event_name} · #{Rails.configuration.x.event_region}".freeze
  NAVY = "1D2B4A".freeze
  SLATE = "5B6478".freeze
  LINE = "D8DCE3".freeze
  ZEBRA = "F4F6F9".freeze
  HEADER = "E9EDF3".freeze

  class_attribute :page_layout, default: :portrait

  def self.filename_stem(stem = nil)
    @filename_stem = stem if stem
    @filename_stem || name.underscore.delete_suffix("_report")
  end

  def filename
    "#{self.class.filename_stem}-#{Date.current.strftime('%Y-%m-%d')}.pdf"
  end

  def draw_qr(pdf, payload, at:, size:)
    modules = Rails.cache.fetch([ "qr-modules", 1, payload ]) { RQRCode::QRCode.new(payload, level: :m).modules }
    cell = size.to_f / modules.size
    left, top = at
    previous = pdf.fill_color
    pdf.fill_color "000000"
    modules.each_with_index do |row, y|
      x = 0
      while x < row.size
        next x += 1 unless row[x]

        start = x
        x += 1 while x < row.size && row[x]
        pdf.fill_rectangle [ left + start * cell, top - y * cell ], (x - start) * cell, cell + 0.05
      end
    end
    pdf.fill_color previous
  end

  def render
    document.tap do |pdf|
      build(pdf)
      page_furniture(pdf)
    end.render
  end

  private
    def build(pdf)
      raise NotImplementedError
    end

    def title
      raise NotImplementedError
    end

    def subtitle
      nil
    end

    def document
      Prawn::Document.new(page_size: "A4", page_layout: self.class.page_layout, compress: true,
                          margin: [ 96, 36, 54, 36 ], info: pdf_info).tap do |pdf|
        pdf.font_families.update("Onest" => FONT_FAMILY)
        pdf.font "Onest"
      end
    end

    def pdf_info
      { Title: title, Author: "FSY Management", Creator: "FSY Management",
        CreationDate: Time.current, Subject: EVENT }
    end

    def page_furniture(pdf)
      pdf.repeat(:all) { letterhead(pdf) }
      pdf.number_pages "Página <page> de <total>",
                       at: [ 0, -22 ], width: pdf.bounds.width, align: :right, size: 8, color: SLATE
      pdf.repeat(:all) do
        pdf.draw_text EVENT, at: [ 0, pdf.bounds.bottom - 22 ], size: 8, color: SLATE
      end
    end

    def letterhead(pdf)
      pdf.canvas do
        top = pdf.bounds.top - 30
        pdf.image mark_path, at: [ 36, top ], fit: [ 34, 34 ]
        pdf.fill_color NAVY
        pdf.text_box title, at: [ 78, top - 2 ], width: pdf.bounds.width - 114, size: 15, style: :bold
        pdf.fill_color SLATE
        pdf.text_box [ subtitle, EVENT ].compact.join(" · "),
                     at: [ 78, top - 21 ], width: pdf.bounds.width - 114, size: 8.5
        pdf.text_box "Generado el #{SpanishDates.long(Date.current, capitalize: false)} de #{Date.current.year}",
                     at: [ 36, top - 40 ], width: pdf.bounds.width - 72, size: 8, align: :right
        pdf.fill_color LINE
        pdf.fill_rectangle [ 36, top - 54 ], pdf.bounds.width - 72, 1
        pdf.fill_color "000000"
      end
    end

    def mark_path
      Rails.root.join("app/assets/images/fsy-mark.png").to_s
    end

    def section_title(pdf, text)
      pdf.fill_color NAVY
      pdf.text text, size: 11, style: :bold
      pdf.fill_color "000000"
      pdf.move_down 4
    end

    def table(pdf, headers, rows, widths: nil, align: {})
      if rows.empty?
        pdf.fill_color SLATE
        pdf.text "Sin registros para este reporte.", size: 10, style: :italic
        pdf.fill_color "000000"
        return
      end

      options = { header: true, width: pdf.bounds.width, cell_style: { size: 8.5, padding: [ 5, 6 ], border_color: LINE, borders: [ :bottom ] } }
      options[:column_widths] = widths if widths
      pdf.table([ headers ] + rows, **options) do |t|
        t.row(0).font_style = :bold
        t.row(0).size = 8
        t.row(0).text_color = NAVY
        t.row(0).background_color = HEADER
        t.row(0).borders = [ :bottom ]
        align.each { |column, direction| t.column(column).align = direction }
        (2...t.row_length).step(2) { |index| t.row(index).background_color = ZEBRA }
      end
      pdf.move_down 10
    end

    def blank(value)
      value.presence || "—"
    end
end
