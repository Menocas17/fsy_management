require "application_system_test_case"

class AgendaManualLinksTest < ApplicationSystemTestCase
  setup do
    first = Rails.configuration.x.event_start_on
    @activities = [ [ first, "09:00", "Estudio del Evangelio" ], [ first, "16:00", "Noche de hogar" ], [ first, "18:00", "Traslado" ],
                    [ first + 1, "09:00", "Estudio del Evangelio" ], [ first + 1, "12:00", "Almuerzo / Ensayo del programa musical" ] ]
                  .map do |day, start, title|
      Activity.create!(title: title, category: :actividad, date: day.to_s, start_time: start, end_time: (Time.zone.parse(start) + 30.minutes).strftime("%H:%M"))
    end
    attach_manual
  end

  def attach_manual
    filler = "Texto de la hoja con indicaciones para el consejero. " * 12
    pdf = Prawn::Document.new
    pdf.text "Antes de empezar", size: 22
    pdf.text "#{filler} La Noche de hogar es importante."
    [ [ "Estudio del Evangelio" ], [ "Preparación", "NOCHE DE HOGAR" ], [ "Estudio del Evangelio" ], [ "Ensayo del programa musical" ] ].each do |headings|
      pdf.start_new_page
      headings.each do |heading|
        pdf.text heading, size: 22
        pdf.text filler * 2
      end
    end
    Manual.for(:lideres).tap do |manual|
      manual.file.attach(io: StringIO.new(pdf.render), filename: "manual.pdf", content_type: "application/pdf")
      manual.save!
    end
  end

  test "it suggests each activity's page in the manual's order, and the activity opens on its section" do
    sign_in_as(users(:one))
    visit agenda_manual_links_path
    click_button "Sugerir páginas"
    assert_selector "[data-manual-links-target='status']", text: "Páginas sugeridas: 4"

    pages = @activities.map { |activity| find("#page-lideres-#{activity.id}").value }
    assert_equal [ "2", "3", "", "4", "5" ], pages
    click_button "Guardar enlaces"
    assert_text "Enlaces guardados"

    reduce_motion
    visit agenda_path(date: @activities[1].day, activity_id: @activities[1].id)
    find("a[data-manual-section='lideres']", visible: true).click
    assert_selector "[data-pdf-reader-target='current']", text: "3"
    assert_selector "[data-page='3'] canvas"
    offset = page.evaluate_script("(() => { const v = document.querySelector('[data-pdf-reader-target=viewport]'); return v.scrollTop - document.querySelector('[data-page=\"3\"]').offsetTop })()")
    assert_operator offset, :>, 50, "baja hasta el título, que no está al inicio de la hoja"
  end
end
