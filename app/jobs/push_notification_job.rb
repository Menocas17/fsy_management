require "web_push"

class PushNotificationJob < ApplicationJob
  queue_as :default

  PRIORITY_PREFIX = { "critica" => "🔴 ", "importante" => "🟠 " }.freeze

  BATCH = 50

  def perform(alert_id, subscription_ids = nil)
    alert = Alert.find_by(id: alert_id)
    return if alert.nil?

    if subscription_ids.nil?
      ids = PushSubscription.where(user: alert.push_recipients).pluck(:id)
      return ids.each_slice(BATCH) { |slice| self.class.perform_later(alert_id, slice) } if ids.size > BATCH

      subscription_ids = ids
    end
    PushSubscription.where(id: subscription_ids).each { |subscription| deliver(subscription, alert) }
  end

  def self.deliver(subscription, message, urgency: "high")
    WebPush.payload_send(
      message: message.to_json,
      endpoint: subscription.endpoint,
      p256dh: subscription.p256dh_key,
      auth: subscription.auth_key,
      vapid: vapid,
      urgency: urgency,
      ttl: 12.hours.to_i
    )
    subscription.update_column(:last_used_at, Time.current)
    nil
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription => error
    subscription.destroy
    "#{error.class.name.demodulize}: el teléfono ya no acepta este registro"
  rescue WebPush::ResponseError => error
    Rails.logger.warn("Push rechazado para #{subscription.id}: #{error.class} #{error.message}")
    "#{error.class.name.demodulize} #{error.response&.code}: #{error.response&.body.to_s.truncate(160)}"
  rescue StandardError => error
    Rails.logger.warn("Push falló para #{subscription.id}: #{error.class} #{error.message}")
    "#{error.class}: #{error.message.truncate(160)}"
  end

  def self.vapid
    {
      public_key: Rails.application.credentials.dig(:vapid, :public_key),
      private_key: Rails.application.credentials.dig(:vapid, :private_key),
      subject: Rails.application.config.x.push_subject
    }
  end

  private
    def deliver(subscription, alert)
      self.class.deliver(subscription, payload(alert))
    end

    def payload(alert)
      {
        title: "#{PRIORITY_PREFIX[alert.priority.to_s]}#{alert.title}",
        options: {
          body: alert.body.to_s.truncate(160),
          icon: "/icon-192.png",
          badge: "/icon.png",
          tag: "alert-#{alert.id}",
          renotify: alert.priority_critica?,
          requireInteraction: alert.priority_critica?,
          vibrate: alert.priority_critica? ? [ 100, 60, 100, 60, 200 ] : [ 90, 60, 90 ],
          silent: false,
          data: { path: alert.link_path.presence || "/alertas/#{alert.id}", priority: alert.priority }
        }
      }
    end
end
