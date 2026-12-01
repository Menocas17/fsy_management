require "test_helper"

class AlertsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as(users(:one)) }

  test "sending an alert records it in the audit log and shows it in the bell" do
    assert_difference -> { Alert.count }, 1 do
      post alerts_path, params: { alert: { title: "Cambio de hora", body: "El devocional inicia a las 9:00.",
                                           audience: "todos", priority: "informativa" } }
    end

    alert = Alert.recent.first
    assert_redirected_to alerts_path
    assert_equal "Administrador del sistema", alert.sender_name
    assert_equal "Envió la alerta «Cambio de hora» a todos los participantes", AuditLog.alertas.recent.first.summary
    assert_equal 1, AuditLog.alertas.count, "the alert records itself once, not twice"

    get menu_notifications_path
    assert_select "[data-alert-id='#{alert.id}']", text: /Cambio de hora/
  end

  test "a role alert only reaches the chosen roles" do
    post alerts_path, params: { alert: { title: "Reunión de logística", body: "A las 6:00 en bodega.",
                                         audience: "por_roles", target_roles: [ "logistica" ], priority: "importante" } }

    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get notifications_path
    assert_response :success
    assert_select "[data-alert-id]", 0
    assert_select "[data-empty-state='notifications']"
  end

  test "an alert to specific people reaches only them, whatever roles were left ticked" do
    maria = participants(:maria)
    get new_alert_path
    assert_select "[data-participant-picker-target=option][data-id='#{maria.id}']", 1
    assert_select "[data-participant-picker-target=option][data-id='#{participants(:juan).id}'] [data-role]" do |button|
      assert_equal "Joven · Barrio La Rotonda", button.first["data-role"]
    end

    post alerts_path, params: { alert: { title: "Pasa por la bodega", body: "Te esperan los gafetes.", audience: "personas",
                                         recipient_ids: [ "", maria.id, maria.id ], target_roles: [ "joven" ], priority: "importante" } }

    alert = Alert.recent.first
    assert_redirected_to alerts_path
    assert_equal [ maria.id ], alert.recipient_ids
    assert_empty alert.target_roles, "a role ticked by mistake would also show it to every joven"
    assert_equal "Envió la alerta «Pasa por la bodega» a María García", AuditLog.alertas.recent.first.summary

    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: maria))
    get notifications_path
    assert_select "[data-alert-id='#{alert.id}']", 1

    sign_out
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))
    get notifications_path
    assert_select "[data-alert-id='#{alert.id}']", 0
  end

  test "an alert to specific people needs at least one real person" do
    assert_no_difference -> { Alert.count } do
      post alerts_path, params: { alert: { title: "Aviso", body: "Texto", audience: "personas",
                                           recipient_ids: [ "", SecureRandom.uuid ], priority: "informativa" } }
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /Elige al menos una persona\./
  end

  test "while the jóvenes are still closed, staff without full access can't pick or reach them" do
    CompanyReveal.close_jovenes!
    director = Participant.create!(first_name: "Luis", last_name: "Rivas", age: 40, gender: "H", rol: "director_logistica",
                                   shirt_number: "m", stake: "bello_horizonte", ward: "la_rotonda")
    sign_out
    sign_in_as(User.create!(email_address: "luis@fsy.com", password: "Director1!", participant: director))
    assert_predicate director.user, :jovenes_hidden?

    get new_alert_path
    assert_select "[data-participant-picker-target=option][data-id='#{participants(:juan).id}']", 0
    assert_select "[data-participant-picker-target=option][data-id='#{participants(:maria).id}']", 1

    assert_no_difference -> { Alert.count } do
      post alerts_path, params: { alert: { title: "Aviso", body: "Texto", audience: "personas",
                                           recipient_ids: [ participants(:juan).id ], priority: "informativa" } }
    end
    assert_response :unprocessable_entity
  end

  test "critical alerts can also be emailed, other priorities can't" do
    # A second account so there is somebody to email; users(:one) stays the superadmin sending the alert.
    User.create!(email_address: "consejera@fsy.com", password: "Consejera1!", participant: participants(:maria))

    assert_no_difference -> { Alert.count } do
      post alerts_path, params: { alert: { title: "Aviso", body: "Texto", audience: "todos", priority: "importante", send_email: "1" } }
    end
    assert_response :unprocessable_entity

    assert_enqueued_emails 1 do
      post alerts_path, params: { alert: { title: "Evacuación", body: "Diríjanse al punto de encuentro.",
                                           audience: "todos", priority: "critica", send_email: "1" } }
    end
    assert Alert.recent.first.priority_critica?
  end

  test "the notifications page marks alerts as read and the bell stops counting them" do
    post alerts_path, params: { alert: { title: "Aviso", body: "Texto", audience: "todos", priority: "informativa" } }
    assert_equal 1, users(:one).reload.unread_alerts_count

    get notifications_path
    # La insignia se dibuja siempre y se oculta: así la campanita puede corregirse sola al volver de la caché.
    assert_select "[data-unread-count]:not([hidden])", 0
    assert_select "[data-unread-count][hidden]", 2
    assert_equal 0, users(:one).reload.unread_alerts_count
  end

  test "only alert managers can open or send alerts" do
    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get new_alert_path
    assert_redirected_to notifications_path

    assert_no_difference -> { Alert.count } do
      post alerts_path, params: { alert: { title: "No", body: "No", audience: "todos", priority: "informativa" } }
    end
  end

  test "deleting from the list removes the card in place and shows the empty state after the last one" do
    alert = Alert.create!(title: "Aviso", body: "Texto", audience: :todos, priority: :informativa, sender_name: "Administrador del sistema")

    get alerts_path
    assert_select "[data-alert-item='#{alert.id}'] [data-alert-dismiss]" # la X, no el bote de basura
    assert_select "[data-alert-item='#{alert.id}'] [data-alert-swipe-delete]"

    Alert.where.not(id: alert.id).delete_all
    assert_difference -> { Alert.count }, -1 do
      delete alert_path(alert), as: :turbo_stream
    end
    assert_response :success
    assert_turbo_stream action: "remove", targets: "[data-alert-item='#{alert.id}']"
    assert_turbo_stream(action: "update", targets: "[data-alerts-sent-total]") { assert_select "template", text: "0 alertas enviadas" }
    assert_turbo_stream(action: "update", targets: "[data-alerts-sent-list]") { assert_select "template", text: /Aún no se han enviado alertas/ }
  end
end
