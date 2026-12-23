require "test_helper"

class SurveyTest < ActiveSupport::TestCase
  def build_survey(**attrs)
    Survey.new({ title: "Tallas", audience: "todos", fields: [ { "type" => "short_text", "label" => "Nombre" } ] }.merge(attrs))
  end

  test "keeps only known keys, cleans options and gives every question an id" do
    survey = build_survey(fields: [ { "type" => "single_choice", "label" => "  Talla ", "options" => "S\nM\n\nM\nL", "required" => "1", "x" => "y" },
                                    { "type" => "number", "label" => "Edad", "id" => "abcdefgh" } ].to_json)

    assert survey.valid?
    talla, edad = survey.fields
    assert_match(/\A[a-z0-9]{8}\z/, talla["id"])
    assert_equal({ "type" => "single_choice", "label" => "Talla", "help" => "", "required" => true, "options" => %w[S M L] }, talla.except("id"))
    assert_equal "abcdefgh", edad["id"]
    assert_not edad.key?("options")
  end

  test "flags bad questions by number" do
    survey = build_survey(fields: [ { "type" => "single_choice", "label" => "Talla", "options" => [ "S" ] }, { "type" => "magic", "label" => "" } ])

    assert_not survey.valid?
    assert_includes survey.errors[:base], "La pregunta 1 necesita al menos dos opciones."
    assert_includes survey.errors[:base], "La pregunta 2 no tiene un tipo válido."
    assert_includes survey.errors[:base], "La pregunta 2 no tiene texto."
  end

  test "a role survey needs roles, and other audiences drop them" do
    assert_not build_survey(audience: "por_roles", target_roles: [ "" ]).valid?
    assert_equal [], build_survey(audience: "staff", target_roles: [ "consejero" ]).tap(&:valid?).target_roles
    assert_equal [ "consejero" ], build_survey(audience: "por_roles", target_roles: [ "consejero", "nadie" ]).tap(&:valid?).target_roles
  end

  test "can't be opened without questions" do
    assert_not build_survey(fields: [], status: :abierta).valid?
    assert build_survey(fields: [], status: :borrador).valid?
  end

  test "who it is for" do
    joven = participants(:juan)
    counselor = participants(:maria)
    staff = build_survey(audience: "staff", status: :abierta).tap(&:save!)
    everyone = build_survey(audience: "todos", status: :abierta).tap(&:save!)
    jovenes = build_survey(audience: "por_roles", target_roles: [ "joven" ], status: :abierta).tap(&:save!)
    build_survey(audience: "todos").save! # borrador: nadie la ve

    assert_equal [ everyone, jovenes ].sort_by(&:id), Survey.for_participant(joven).sort_by(&:id)
    assert_equal [ everyone, staff ].sort_by(&:id), Survey.for_participant(counselor).sort_by(&:id)
    assert staff.aimed_at?(counselor)
    assert_not staff.aimed_at?(joven)
  end

  test "past its closing day it no longer takes answers" do
    survey = build_survey(status: :abierta, closes_on: Date.yesterday)
    assert_not survey.accepting_responses?
    assert_equal "cerrada", survey.effective_status
  end

  test "opening it sends one alert to its audience, linking to it" do
    survey = build_survey(audience: "staff").tap(&:save!)

    assert_difference -> { Alert.count }, 1 do
      survey.publish!(by: users(:one))
    end
    alert = Alert.recent.first
    assert survey.reload.abierta?
    assert alert.source_encuesta?
    assert alert.audience_por_roles?
    assert_not_includes alert.target_roles, "joven"
    assert_includes alert.target_roles, "consejero"
    assert_equal "/encuestas/#{survey.id}", alert.link_path
  end
end
