# Un archivo subido en una respuesta: lo abre quien maneja la encuesta o quien lo subió, por un enlace que vence
# en minutos (los archivos pueden ser documentos personales).
class SurveyFilesController < ApplicationController
  include ActiveStorage::SetCurrent
  allow_jovenes

  def show
    survey = Survey.find(params[:survey_id])
    attachment = ActiveStorage::Attachment.find_by!(id: params[:attachment_id], record_type: "SurveyResponse", name: "uploads",
                                                     record_id: survey.responses.select(:id))
    own = attachment.record.participant_id == Current.user.participant&.id
    return redirect_to survey_path(survey), alert: "Ese archivo no es tuyo." unless own || can_manage_survey?(survey)

    redirect_to attachment.url(expires_in: 5.minutes, disposition: params[:descargar] ? "attachment" : "inline"), allow_other_host: true
  end
end
