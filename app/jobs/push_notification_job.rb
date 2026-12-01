require "web_push"

# Envía una alerta a los dispositivos suscritos. Va en segundo plano porque cada dispositivo
# es una petición a su propio servidor de push (Google, Apple, Mozilla…).
class PushNotificationJob < ApplicationJob
  queue_as :default

  PRIORITY_PREFIX = { "critica" => "🔴 ", "importante" => "🟠 " }.freeze

  # Cada envío es una petición al servidor de push del teléfono. Una alerta a todos son cientos: en un solo job
  # ocupaba un hilo durante minutos (y un fallo a la mitad dejaba al resto sin aviso). Se reparte en tandas.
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

  # Un aviso a un dispositivo. Devuelve nil si salió, o por qué no (también lo usa la prueba de Configuración,
  # PushSubscriptionsController#test, para mostrarle a la persona qué contestó el servidor de push).
  # La urgencia es la señal para el servicio de push del teléfono (Google, Apple), no la prioridad que se ve en la
  # app: con «normal», Android en reposo y el iPhone retienen el aviso y lo entregan en tanda, a veces hasta que se
  # vuelve a usar el teléfono. Toda alerta sale «high»; lo que distingue a una crítica (🔴, insistir, vibrar
  # distinto) va en el payload.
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
    # El navegador ya no quiere saber nada de este endpoint: se borra y no se reintenta.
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
          # Android respeta esta vibración; en iPhone el sonido lo gobierna el sistema.
          vibrate: alert.priority_critica? ? [ 100, 60, 100, 60, 200 ] : [ 90, 60, 90 ],
          silent: false,
          data: { path: alert.link_path.presence || "/alertas/#{alert.id}", priority: alert.priority }
        }
      }
    end
end
