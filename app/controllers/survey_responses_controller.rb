# Responder una encuesta (SurveyResponse): una vez por persona, solo mientras esté abierta y si va dirigida a ella.
class SurveyResponsesController < ApplicationController
  allow_jovenes
  rate_limit to: 20, within: 1.minute, only: :create, with: -> { redirect_to surveys_path, alert: "Espera un momento antes de volver a enviar." }

  def create
    @survey = Survey.find(params[:survey_id])
    participant = Current.user.participant
    return redirect_to survey_path(@survey), alert: "Para responder necesitas una ficha de participante." unless participant
    return redirect_to survey_path(@survey), notice: "Ya habías respondido esta encuesta." if @survey.responses.exists?(participant: participant)

    @response = @survey.responses.new(participant: participant)
    @response.assign_answers(params.fetch(:answers, {}))
    if @response.save
      redirect_to survey_path(@survey), notice: "¡Gracias! Tu respuesta quedó guardada."
    else
      @manageable = can_manage_survey?(@survey)
      flash.now[:alert] = "Revisa lo marcado en rojo#{' y vuelve a elegir los archivos' if @survey.file_fields.any?} antes de enviar."
      render "surveys/show", status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to survey_path(@survey), notice: "Ya habías respondido esta encuesta."
  end
end
