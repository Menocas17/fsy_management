class ActivityNotesController < ApplicationController
  allow_hotel
  before_action :require_note_writer!

  def update
    activity = Activity.visible_to(Current.user.participant).find(params[:activity_id])
    note = ActivityNote.write(activity, Current.user.participant, params[:note_text].to_s, base: params[:base])
    return render(json: { error: note.errors.full_messages.to_sentence }, status: :unprocessable_entity) if note.errors.any?

    render json: { text: note.body, version: note.version }
  end

  private
    def require_note_writer!
      head :forbidden unless Current.user.activity_notes_writer?
    end
end
