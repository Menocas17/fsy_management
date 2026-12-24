class RegistrationPosterReport < ApplicationReport
  filename_stem "autorregistro"

  QR_SIZE = 330

  def initialize(link, url:)
    @link = link
    @url = url
  end

  private
    def title
      "Autorregistro · #{@link.display_title}"
    end

    def subtitle
      @link.audience_label
    end

    def page_furniture(pdf)
      pdf.repeat(:all) { letterhead(pdf) }
    end

    def build(pdf)
      width = pdf.bounds.width
      pdf.move_down 18
      pdf.fill_color NAVY
      pdf.text heading, size: 30, style: :bold, align: :center
      pdf.move_down 8
      pdf.fill_color SLATE
      pdf.text "Escanea el código con la cámara del teléfono y llena tus datos. El equipo los revisa y crea tu ficha.",
               size: 13, align: :center, leading: 3
      pdf.move_down 26
      top = pdf.cursor
      draw_qr(pdf, @url, at: [ (width - QR_SIZE) / 2.0, top ], size: QR_SIZE)
      pdf.move_down QR_SIZE + 22
      pdf.fill_color SLATE
      pdf.text "O abre este enlace:", size: 10, align: :center
      pdf.fill_color NAVY
      pdf.text @url, size: 10, align: :center
      pdf.move_down 24
      pdf.fill_color "000000"
      [ "Ten a mano tu fecha de nacimiento y el teléfono de tu contacto de emergencia.",
        "Tómate una foto de frente y con buena luz: será la de tu ficha.",
        "Si tienes alguna alergia, medicina o dieta, escríbela." ].each_with_index do |line, index|
        pdf.text "#{index + 1}.  #{line}", size: 12, leading: 2
        pdf.move_down 6
      end
    end

    def heading
      @link.for_joven? ? "¿Llegaste sin registro? Regístrate aquí" : "Regístrate para el FSY"
    end
end
