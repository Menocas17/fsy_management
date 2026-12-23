class NotificationsController < ApplicationController
  allow_jovenes
  skip_before_action :block_writes_while_viewing_as, only: :read
  def index
    @pagy, @alerts = pagy(Alert.inbox_for(Current.user).includes(images_attachments: :blob).recent)
    mark_read
  end

  def read
    mark_read
    head :no_content
  end

  def menu
    @alerts = Alert.inbox_for(Current.user).recent.limit(5).to_a
    render partial: "shared/notifications_menu", locals: { alerts: @alerts }
  end

  def count
    render json: { unread: Current.user&.unread_alerts_count.to_i }
  end

  def destroy
    alert = Alert.visible_to(Current.user.participant).find(params[:id])
    Current.user.alert_dismissals.find_or_create_by!(alert: alert)

    respond_to do |format|
      format.turbo_stream { render turbo_stream: inbox_streams(removed: alert) }
      format.html { redirect_back_or_to notifications_path, status: :see_other }
    end
  end

  def clear
    Current.user.update_column(:alerts_cleared_at, Time.current)
    Current.user.alert_dismissals.delete_all

    respond_to do |format|
      format.turbo_stream { render turbo_stream: inbox_streams }
      format.html { redirect_back_or_to notifications_path, status: :see_other, notice: "Notificaciones limpias." }
    end
  end

  private
    def mark_read
      Current.user&.update_column(:alerts_read_at, Time.current) unless Current.viewing_as?
    end

    def inbox_streams(removed: nil)
      remaining = Alert.inbox_for(Current.user).count
      unread = Current.user.unread_alerts_count

      streams = [ turbo_stream.update_all("[data-unread-count]", unread.positive? ? unread.to_s : "") ]
      streams << turbo_stream.remove_all("[data-alert-item='#{removed.id}']") if removed
      streams << turbo_stream.update_all("[data-alerts-total]", helpers.alerts_total_label(remaining))
      if remaining.zero?
        streams << turbo_stream.update_all("[data-alerts-list]", partial: "notifications/empty_state")
        streams << turbo_stream.remove_all("[data-alerts-when-any]")
      end
      streams
    end
end
