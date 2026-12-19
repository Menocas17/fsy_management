# Resolver a mano una fila en espera de una carga masiva: corregirla, aprobarla (entra a la base con su
# asignación, si ya nada la bloquea) o descartarla. Siempre se vuelve al informe de la carga.
class ParticipantImportRowsController < ApplicationController
  before_action :require_participant_import!
  before_action :set_row

  def edit
  end

  def update
    values = @row.values.merge(params.expect(row: ParticipantImportRow::EDITABLE.keys).to_h.transform_values(&:presence))
    values["rol"] = "joven" unless can_import_staffing? # el registro corrige jóvenes, no crea staff
    @row.update!(values: values)
    @row.reevaluate!
    redirect_to back_to_report, notice: @row.blocking? ? "Guardado. Todavía tiene algo que resolver." : "Guardado: ya se puede aprobar."
  end

  def approve
    if !can_import_staffing? && @row.evaluator.build.rol != "joven"
      return redirect_to back_to_report, alert: "#{@row.name} entraría como staff: eso lo aprueba quien tiene acceso total."
    end

    if @row.approve!(actor_name)
      record_audit!(category: :participantes, action: "created", target: @row.participant,
                    summary: "Aprobó a #{@row.participant.full_name} desde la carga «#{@import.filename}»")
      redirect_to back_to_report, notice: "#{@row.participant.full_name} entró a la base."
    else
      redirect_to back_to_report, alert: "#{@row.name} todavía tiene algo que resolver: corrígelo antes de aprobar."
    end
  end

  # «Es esta persona»: la fila es alguien que ya está (una de las fichas con las que choca) y solo le falta
  # su compañía. Lo hace quien puede ponerle compañía a un joven.
  def assign
    return redirect_to(back_to_report, alert: "No puedes asignar compañías a los jóvenes.") unless can_suggest_company?

    participant = Participant.find_by(id: @row.issues.filter_map { _1["match_id"] }.find { _1 == params[:match_id] })
    return redirect_to(back_to_report, alert: "Esa ficha no es una de las que choca con la fila.") unless participant

    if @row.assign_to!(participant, actor_name)
      record_audit!(category: :companias, action: "updated", target: participant,
                    summary: "Puso a #{participant.full_name} en la #{participant.company.name} desde la carga «#{@import.filename}»")
      redirect_to back_to_report, notice: "#{participant.full_name} quedó en la #{participant.company.name}."
    else
      redirect_to back_to_report, alert: "No se pudo: #{@row.errors.full_messages.to_sentence}."
    end
  end

  def discard
    @row.discard!(actor_name)
    redirect_to back_to_report, notice: "Se descartó la fila #{@row.row_number} (#{@row.name})."
  end

  private
    def set_row
      @import = ParticipantImport.find(params[:participant_import_id])
      @row = @import.rows.pending.find(params[:id])
    end

    def actor_name
      Current.user.participant&.full_name || "Administrador del sistema"
    end

    def back_to_report
      participant_import_path(@import, anchor: "fila-#{@row.row_number}")
    end
end
