class TaskChecksController < ApplicationController
  before_action :require_preparer!

  def update
    task = ActivityTask.find(params[:task_id])
    check = TaskCheck.mark(task, Current.user.participant, ActiveModel::Type::Boolean.new.cast(params[:done]) || false)
    render json: { done: check.done, version: check.version }
  end

  private
    def require_preparer!
      head :forbidden unless Current.user.activity_preparer?
    end
end
