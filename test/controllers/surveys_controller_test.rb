require "test_helper"

class SurveysControllerTest < ActionDispatch::IntegrationTest
  FIELDS = [ { "id" => "talla001", "type" => "single_choice", "label" => "Talla de camiseta", "options" => %w[S M L], "required" => true },
             { "id" => "nota0001", "type" => "long_text", "label" => "Comentarios" },
             { "id" => "docu0001", "type" => "file", "label" => "Documento" } ].freeze

  setup do
    @joven = User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  def open_survey(**attrs)
    Survey.create!({ title: "Tallas", audience: "todos", status: :abierta, published_at: Time.current, fields: FIELDS }.merge(attrs))
  end

  def logistics_director
    participant = Participant.create!(first_name: "Luis", last_name: "Mena", age: 30, stake: "las_americas", shirt_number: "l", gender: "H", rol: :director_logistica)
    User.create!(email_address: "luis@fsy.com", password: "Logistica1!", participant: participant)
  end

  test "full access builds a draft, then saves and opens it, which alerts its audience" do
    sign_in_as(users(:one))
    get new_survey_path
    assert_response :success
    assert_select "#survey-form[data-controller=survey-builder]"
    assert_select "[data-add-type]", Survey::FIELD_TYPES.size

    assert_difference -> { Survey.count }, 1 do
      post surveys_path, params: { survey: { title: "Tallas", audience: "staff", fields: FIELDS.to_json, target_roles: [ "" ] } }
    end
    survey = Survey.recent.first
    assert_redirected_to edit_survey_path(survey)
    assert survey.borrador?
    assert_equal "Creó la encuesta «Tallas»", AuditLog.encuestas.recent.first.summary

    assert_difference -> { Alert.count }, 1 do
      patch survey_path(survey), params: { publicar: "1", survey: { title: "Tallas del staff", fields: survey.fields.to_json } }
    end
    assert_redirected_to results_survey_path(survey)
    assert survey.reload.abierta?
    assert_equal "Tallas del staff", survey.title
    assert_equal "Nueva encuesta: Tallas del staff", Alert.recent.first.title
  end

  test "a survey without questions can't be opened" do
    sign_in_as(users(:one))
    post surveys_path, params: { survey: { title: "Vacía", audience: "todos", fields: "[]" }, publicar: "1" }
    survey = Survey.recent.first
    assert_redirected_to edit_survey_path(survey)
    assert survey.reload.borrador?
    assert_equal "Agrega al menos una pregunta antes de abrirla.", flash[:alert]
  end

  test "a joven sees and answers a survey for them once" do
    survey = open_survey
    sign_in_as(@joven)

    get surveys_path
    assert_response :success
    assert_select "[data-pending-surveys] [data-survey-card='#{survey.id}']"

    get survey_path(survey)
    assert_select "#survey-response-form [data-answer-field]", 3

    assert_difference -> { SurveyResponse.count }, 1 do
      post survey_response_path(survey), params: { answers: { "talla001" => "M", "nota0001" => "Gracias",
                                                              "docu0001" => [ fixture_file_upload("manual.pdf", "application/pdf") ] } }
    end
    assert_redirected_to survey_path(survey)
    follow_redirect!
    assert_select "[data-survey-answered]", text: /Ya respondiste.*Talla de camiseta.*M.*manual\.pdf/m

    assert_no_difference -> { SurveyResponse.count } do
      post survey_response_path(survey), params: { answers: { "talla001" => "L" } }
    end
    assert_equal "M", SurveyResponse.last.answers["talla001"]

    get surveys_path
    assert_select "[data-done-surveys]", text: /Tallas.*Respondida/m
  end

  test "a wrong answer comes back marked on its question" do
    survey = open_survey
    sign_in_as(@counselor)

    assert_no_difference -> { SurveyResponse.count } do
      post survey_response_path(survey), params: { answers: { "nota0001" => "Hola" } }
    end
    assert_response :unprocessable_entity
    assert_select "[data-answer-field=talla001] [data-answer-error]", text: /es obligatoria/
    assert_select "textarea[name='answers[nota0001]']", text: "Hola"
  end

  test "nobody outside the audience answers, nor anyone once it closed" do
    staff_only = open_survey(audience: "staff")
    sign_in_as(@joven)
    get survey_path(staff_only)
    assert_redirected_to surveys_path
    post survey_response_path(staff_only), params: { answers: { "talla001" => "M" } }
    assert_equal 0, SurveyResponse.count

    closed = open_survey(status: :cerrada)
    get survey_path(closed)
    assert_select "[data-empty-state=survey-closed]"
    post survey_response_path(closed), params: { answers: { "talla001" => "M" } }
    assert_equal 0, SurveyResponse.count
  end

  test "a draft stays hidden from respondents" do
    draft = open_survey(status: :borrador)
    sign_in_as(@counselor)
    get surveys_path
    assert_select "[data-survey-card='#{draft.id}']", 0
    get survey_path(draft)
    assert_redirected_to surveys_path
  end

  test "only managers build surveys or see results" do
    survey = open_survey
    sign_in_as(@counselor)
    get new_survey_path
    assert_redirected_to surveys_path
    get results_survey_path(survey)
    assert_redirected_to surveys_path
    get export_survey_path(survey)
    assert_redirected_to surveys_path

    sign_in_as(@joven)
    get edit_survey_path(survey)
    assert_redirected_to dashboard_path
  end

  test "results summarize the answers, list who is missing and export to Excel" do
    survey = open_survey
    SurveyResponse.new(survey: survey, participant: participants(:juan)).tap { |r| r.assign_answers("talla001" => "M", "nota0001" => "Todo bien") }.save!
    sign_in_as(users(:one))

    get results_survey_path(survey)
    assert_response :success
    assert_select "[data-survey-kpi=respuestas]", text: "1"
    assert_select "[data-summary-field=talla001]", text: /M\s*1 · 100 %/
    assert_select "[data-summary-field=nota0001]", text: /Todo bien.*Juan/m

    get results_survey_path(survey, vista: "faltan")
    assert_select "[data-survey-missing]", text: /#{participants(:maria).full_name}/
    assert_select "[data-survey-missing]", text: /#{participants(:juan).full_name}/, count: 0

    get export_survey_path(survey)
    assert_response :success
    assert_equal SurveyWorkbook::CONTENT_TYPE, response.media_type
    sheet = Roo::Excelx.new(StringIO.new(response.body)).sheet(0)
    assert_equal [ "Nombre", "Rol", "Respondió el", "Talla de camiseta", "Comentarios", "Documento" ], sheet.row(1)
    assert_equal "M", sheet.row(2)[3]
  end

  test "closing and reopening is logged" do
    survey = open_survey
    sign_in_as(users(:one))
    patch close_survey_path(survey)
    assert survey.reload.cerrada?
    patch reopen_survey_path(survey)
    assert survey.reload.abierta?
    assert_equal %w[reopened closed], AuditLog.encuestas.recent.limit(2).pluck(:action)
  end

  test "a question with answers keeps its type" do
    survey = open_survey
    SurveyResponse.new(survey: survey, participant: participants(:juan)).tap { |r| r.assign_answers("talla001" => "M") }.save!
    sign_in_as(users(:one))

    changed = survey.fields.map { |field| field["id"] == "nota0001" ? field.merge("type" => "number") : field }
    patch survey_path(survey), params: { survey: { fields: changed.to_json } }
    assert_equal "long_text", survey.reload.field("nota0001")["type"]
  end

  test "the logistics director only builds surveys for the committee, and manages only theirs" do
    sign_in_as(logistics_director)
    post surveys_path, params: { survey: { title: "Turnos", audience: "todos", target_roles: %w[logistica joven], fields: FIELDS.to_json } }
    survey = Survey.recent.first
    assert survey.audience_por_roles?
    assert_equal [ "logistica" ], survey.target_roles

    other = open_survey
    get results_survey_path(other)
    assert_redirected_to surveys_path
    get results_survey_path(survey)
    assert_response :success
  end

  test "files open only for whoever manages the survey or uploaded them" do
    survey = open_survey(audience: "todos")
    answer = SurveyResponse.new(survey: survey, participant: participants(:juan))
    answer.assign_answers("talla001" => "M", "docu0001" => [ Rack::Test::UploadedFile.new(file_fixture("manual.pdf"), "application/pdf") ])
    answer.save!
    upload = answer.uploads.first

    sign_in_as(@counselor)
    get survey_file_path(survey, upload.id)
    assert_redirected_to survey_path(survey)

    sign_in_as(@joven)
    get survey_file_path(survey, upload.id)
    assert_response :redirect
    assert_match %r{/rails/active_storage/}, response.location

    sign_in_as(users(:one))
    get survey_file_path(survey, upload.id)
    assert_match %r{/rails/active_storage/}, response.location
  end
end
