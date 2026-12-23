require "test_helper"

class SurveyResponseTest < ActiveSupport::TestCase
  setup do
    @survey = Survey.create!(title: "Datos", audience: "todos", status: :abierta, fields: [
      { "id" => "texto001", "type" => "short_text", "label" => "Nombre", "required" => true },
      { "id" => "numero01", "type" => "number", "label" => "Edad" },
      { "id" => "fecha001", "type" => "date", "label" => "Llegada" },
      { "id" => "talla001", "type" => "single_choice", "label" => "Talla", "options" => %w[S M L] },
      { "id" => "comida01", "type" => "multiple_choice", "label" => "Comidas", "options" => %w[Desayuno Almuerzo Cena] },
      { "id" => "sino0001", "type" => "yes_no", "label" => "¿Viene?" },
      { "id" => "archivo1", "type" => "file", "label" => "Documento" }
    ])
  end

  def respond(answers, participant = participants(:juan))
    SurveyResponse.new(survey: @survey, participant: participant).tap { |response| response.assign_answers(answers) }
  end

  test "cleans every kind of answer" do
    response = respond({ "texto001" => " Juan ", "numero01" => "1,500", "fecha001" => "24/12/2026", "talla001" => "M",
                         "comida01" => [ "Cena", "Merienda", "Desayuno" ], "sino0001" => "si", "otra" => "nada" })

    assert response.save, response.errors.full_messages.inspect
    assert_equal({ "texto001" => "Juan", "numero01" => 1500, "fecha001" => "2026-12-24", "talla001" => "M",
                   "comida01" => %w[Cena Desayuno], "sino0001" => "si" }, response.answers)
    assert_equal "24/12/2026", response.display_value(@survey.field("fecha001"))
    assert_equal "Sí", response.display_value(@survey.field("sino0001"))
  end

  test "marks each wrong answer on its question" do
    response = respond({ "numero01" => "doce", "fecha001" => "31/02/2026", "talla001" => "XXL", "sino0001" => "tal vez" })

    assert_not response.save
    assert_equal "es obligatoria.", response.errors_by_field["texto001"]
    assert_equal "tiene que ser un número.", response.errors_by_field["numero01"]
    assert_equal "tiene que ser una fecha (día/mes/año).", response.errors_by_field["fecha001"]
    assert_equal "no es una de las opciones.", response.errors_by_field["talla001"]
    assert_equal "tiene que ser sí o no.", response.errors_by_field["sino0001"]
  end

  test "stores uploaded files on their question and rejects other types" do
    pdf = Rack::Test::UploadedFile.new(file_fixture("manual.pdf"), "application/pdf")
    response = respond({ "texto001" => "Juan", "archivo1" => [ pdf ] })
    assert response.save, response.errors.full_messages.inspect
    files = response.reload.files_for(@survey.field("archivo1"))
    assert_equal [ "manual.pdf" ], files.map { |upload| upload.filename.to_s }

    fake = Rack::Test::UploadedFile.new(StringIO.new("#!/bin/sh\necho hola"), "image/png", original_filename: "foto.png")
    other = respond({ "texto001" => "María", "archivo1" => [ fake ] }, participants(:maria))
    assert_not other.save
    assert_match(/imagen, un PDF/, other.errors_by_field["archivo1"])
  end

  test "one answer per person, only while open and only for its audience" do
    assert respond({ "texto001" => "Juan" }).save
    assert_not respond({ "texto001" => "Otra vez" }).save

    @survey.update!(audience: "staff")
    assert_includes respond({ "texto001" => "Juan" }, participants(:juan)).tap(&:valid?).errors[:base], "Esta encuesta no es para ti."
    @survey.close!
    assert_includes respond({ "texto001" => "María" }, participants(:maria)).tap(&:valid?).errors[:base], "Esta encuesta ya no recibe respuestas."
  end
end
