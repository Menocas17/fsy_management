require "test_helper"
require "turbo/broadcastable/test_helper"

class CheckinsControllerTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper
  setup do
    sign_in_as(users(:one))
    @company = Company.create!(number: 3)
    @joven = participants(:juan)
    @joven.update!(company: @company, room: "204", medical_information: "Alérgico al maní")
    ScanWindow.activate!(ScanWindow.arrival)
  end

  test "the screen shows how many are still missing" do
    get checkins_path

    assert_response :success
    assert_select "[data-arrived]", text: "0"
    assert_includes response.body, "de 1 jóvenes registrados"
  end

  test "only the last 10 show under the scanner, with a link to all of them" do
    jovenes = 12.times.map do |i|
      Participant.create!(first_name: "Joven#{i}", last_name: "Prueba", age: 16, gender: "H", rol: "joven",
                          stake: "las_americas", ward: "las_mercedes", shirt_number: "m")
    end
    jovenes.each_with_index { |joven, i| Checkin.create!(participant: joven, recorded_at: i.minutes.ago, recorded_by_name: "Admin") }

    get checkins_path
    assert_select "[data-recent-checkins] li", 10
    assert_select "a[data-all-checkins][href='#{registered_checkins_path}']", text: "Ver todos"

    get registered_checkins_path
    assert_response :success
    assert_select "[data-all-checkins] li", 12
    assert_select "[data-all-checkins] [data-action*='askVoid']", false
    assert_select "[data-all-checkins-table] tbody tr", 12

    jovenes.first.update!(first_name: "Sofía")
    get registered_checkins_path(query: "sofia prue")
    assert_select "[data-all-checkins-table] tbody tr", 1
    assert_select "[data-all-checkins-table]", text: /Sofía Prueba/

    get registered_checkins_path(query: "nadie así")
    assert_select "[data-empty-state='all-checkins']", text: /Nadie con ese nombre/
  end

  test "the registered list filters by stake and ward" do
    [ %w[Ana las_americas las_mercedes], %w[Bea las_americas bocana], %w[Ceci villa_flor villa_flor] ].each do |name, stake, ward|
      joven = Participant.create!(first_name: name, last_name: "Prueba", age: 16, gender: "M", rol: "joven", stake: stake, ward: ward, shirt_number: "m")
      Checkin.create!(participant: joven, recorded_at: Time.current, recorded_by_name: "Admin")
    end

    get registered_checkins_path(stake: "las_americas")
    assert_select "[data-all-checkins-table] tbody tr", 2
    assert_select "[data-stake-ward-filters] select[name='ward'] option[value='bocana']"

    get registered_checkins_path(stake: "las_americas", ward: "bocana")
    assert_select "[data-all-checkins-table] tbody tr", 1
    assert_select "[data-all-checkins-table]", text: /Bea Prueba/

    get registered_checkins_path(stake: "villa_flor", ward: "bocana")
    assert_select "[data-all-checkins-table] tbody tr", 1, "a ward from another stake is ignored"
  end

  test "what gets registered goes up to everyone's list on its own, and what gets voided leaves it" do
    get checkins_path
    assert_select "turbo-cable-stream-source"
    assert_select "ul#recent_checkins[data-recent-checkins]"

    streams = perform_enqueued_jobs do
      capture_turbo_stream_broadcasts(:arrival_checkins) do
        2.times do |i|
          post register_checkins_path, params: { checkins: [ { client_token: "a#{i}", participant_id: @joven.id, recorded_at: Time.current.iso8601 } ] }, as: :json
        end
      end
    end
    assert_equal 1, streams.size
    assert_equal [ "prepend", "recent_checkins" ], [ streams.first["action"], streams.first["target"] ]
    assert_includes streams.first.to_html, @joven.full_name

    checkin = Checkin.sole
    assert_turbo_stream_broadcasts :arrival_checkins, count: 1 do
      post register_checkins_path, params: { checkins: [ { kind: "void", client_token: "v1", record_id: checkin.id, reason: "otro" } ] }, as: :json
    end
    assert_not Checkin.exists?(checkin.id)
  end

  test "the scanner keeps a spot below the camera for the last scan" do
    get checkins_path

    assert_select "[data-checkin-scanner-target='card'][data-action*='dismissCard']"
    assert_select "[data-last-scan][hidden]"
  end

  test "the roster is what lets the device work without signal" do
    get checkins_roster_path, headers: { "Accept" => "application/json" }

    assert_response :success
    person = response.parsed_body["people"].first
    assert_equal @joven.full_name, person["name"]
    assert_equal "Compañía 3", person["company"]
    assert_equal @joven.stake.titleize, person["stake"]
    assert_equal Participant::GENDER_LABELS[@joven.gender], person["gender"]
    assert_equal participant_path(@joven, from: "escaner", volver: checkins_path), person["url"]
    assert_nil person["care"], "los datos médicos no viajan al padrón del dispositivo"
    assert_nil person["photo"], "sin foto en la ficha, la tarjeta pinta las iniciales"
    refute person["arrived"]
  end

  test "the roster carries each photo's small thumbnail, to check the face against the badge" do
    @joven.avatar.attach(io: file_fixture("tiny.png").open, filename: "foto.png", content_type: "image/png")

    get checkins_roster_path, headers: { "Accept" => "application/json" }

    person = response.parsed_body["people"].find { |candidate| candidate["id"] == @joven.id }
    assert_predicate person["photo"], :present?
  end

  test "a scan registers the arrival with who took it" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "abc" } ] }, as: :json

    assert_response :success
    assert_equal "registered", response.parsed_body["results"].first["status"]
    assert_equal 1, response.parsed_body["arrived"]
    assert @joven.reload.arrived?
    assert_equal "Administrador del sistema", Checkin.last.recorded_by_name
  end

  test "resending the queue after the signal comes back does not duplicate" do
    scan = { participant_id: @joven.id, client_token: "mismo-token" }

    assert_difference -> { Checkin.count }, 1 do
      2.times { post register_checkins_path, params: { checkins: [ scan ] }, as: :json }
    end

    assert_equal "already", response.parsed_body["results"].first["status"]
  end

  test "scanning the same person twice says they were already in" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "uno" } ] }, as: :json
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "dos" } ] }, as: :json

    assert_equal 1, Checkin.count
    assert_equal "already", response.parsed_body["results"].first["status"]
  end

  test "the arrival keeps the time of the scan, not of the sync" do
    scanned_at = 40.minutes.ago

    post register_checkins_path,
         params: { checkins: [ { participant_id: @joven.id, client_token: "tarde", recorded_at: scanned_at.iso8601 } ] },
         as: :json

    assert_in_delta scanned_at, Checkin.last.recorded_at, 1.second
  end

  test "a made-up code is reported instead of blowing up the batch" do
    post register_checkins_path,
         params: { checkins: [ { participant_id: SecureRandom.uuid, client_token: "raro" },
                               { participant_id: @joven.id, client_token: "bueno" } ] }, as: :json

    statuses = response.parsed_body["results"].map { |result| result["status"] }
    assert_equal [ "unknown", "registered" ], statuses
    assert_equal 1, Checkin.count
  end

  test "the registration committee can register" do
    area = LogisticsArea.create!(name: "Registro de prueba", checkin: true)
    member = Participant.create!(first_name: "Rosa", last_name: "Registro", age: 28, stake: "las_americas",
                                 shirt_number: "m", gender: "M", rol: :logistica, logistics_area: area)
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Registro1!", participant: member))

    get checkins_path
    assert_response :success

    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "x" } ] }, as: :json
    assert_equal member.full_name, Checkin.last.recorded_by_name
  end

  test "logistics outside that committee may look but not register" do
    area = LogisticsArea.create!(name: "Decoración de prueba")
    member = Participant.create!(first_name: "Luis", last_name: "Decora", age: 28, stake: "las_americas",
                                 shirt_number: "l", gender: "H", rol: :logistica, logistics_area: area)
    sign_in_as(User.create!(email_address: "luis@fsy.com", password: "Decora11!", participant: member))

    get checkins_path
    assert_redirected_to dashboard_path

    assert_no_difference -> { Checkin.count } do
      post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "y" } ] }, as: :json
    end
  end

  test "a consejero cannot register arrivals" do
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get checkins_path
    assert_redirected_to dashboard_path
  end

  test "with nothing active the scanner is closed: no scanner, no roster, no registrations" do
    ScanWindow.activate!(nil)

    get checkins_path
    assert_select "[data-scan-closed-card]", text: /no está abierto/
    assert_select "[data-controller='checkin-scanner']", 0

    get checkins_roster_path, headers: { "Accept" => "application/json" }
    assert_response :forbidden

    assert_no_difference -> { Checkin.count } do
      post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "x1" } ] }, as: :json
    end
    assert_equal "closed", response.parsed_body["results"].first["status"]
  end

  test "whoever opens registrations activates the closed one right there and comes back to the scanner" do
    ScanWindow.activate!(nil)
    get checkins_path
    assert_select "[data-scan-closed-card] form[data-turbo-confirm*='registro de llegadas'] button[data-scan-activate='arrival']",
                  text: /Activar registro de llegadas/

    patch scan_windows_settings_path, params: { scan: "arrival", volver: checkins_path }
    assert_redirected_to checkins_path
    assert ScanWindow.arrival.active?
    follow_redirect!
    assert_select "[data-controller='checkin-scanner']", 1
  end

  test "opening a training from its closed page warns which registration closes" do
    training = Training.create!(name: "Repaso", held_on: Date.current)

    get checkins_path(training_id: training.id)
    assert_select "form[data-turbo-confirm-detail*='Se cerrará el registro de la llegada'] button[data-scan-activate='training:#{training.id}']",
                  text: /Activar este registro/
  end

  test "a registrar who can't open registrations only reads who does" do
    area = LogisticsArea.create!(name: "Registro cerrado", checkin: true)
    member = Participant.create!(first_name: "Rosa", last_name: "Paz", age: 30, stake: "las_americas",
                                 shirt_number: "m", gender: "M", rol: :logistica, logistics_area: area)
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Registro1!", participant: member))
    ScanWindow.activate!(nil)

    get checkins_path
    assert_select "[data-scan-closed-card]", text: /Lo activa el director de logística/
    assert_select "[data-scan-activate]", 0
  end

  test "what was scanned offline while the arrival was active syncs after switching to a training" do
    training = Training.create!(name: "Hoy", held_on: Date.current)
    ScanWindow.activate!(nil)
    travel_to(2.hours.ago) { ScanWindow.activate!(ScanWindow.arrival) }
    ScanWindow.activate!(ScanWindow.for(training))

    assert_difference -> { Checkin.count }, 1 do
      post register_checkins_path, as: :json, params: { checkins: [
        { participant_id: @joven.id, client_token: "late", recorded_at: 1.hour.ago.iso8601 },
        { participant_id: participants(:maria).id, client_token: "after" } ] }
    end
    assert_equal %w[registered closed], response.parsed_body["results"].map { |result| result["status"] }
  end

  test "only the active training is scanned, without a selector between registrations" do
    other = Training.create!(name: "Diciembre", held_on: 2.months.from_now.to_date)
    today = Training.create!(name: "Hoy", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(today))

    get checkins_path
    assert_redirected_to checkins_path(training_id: today.id)

    get checkins_path(training_id: today.id)
    assert_select "[data-scan-current]", text: /Hoy/
    assert_select "[data-scan-modes]", 0
    assert_select "[data-controller='checkin-scanner']", 1

    get checkins_path(training_id: other.id)
    assert_select "[data-scan-closed-card]"
  end

  test "the short badge code typed by hand registers too" do
    @joven.update_columns(code: "P-0421")

    assert_difference -> { Checkin.count }, 1 do
      post register_checkins_path, params: { checkins: [ { participant_id: "421", client_token: "by-code" } ] }, as: :json
    end

    get checkins_roster_path, headers: { "Accept" => "application/json" }
    assert_equal "P-0421", response.parsed_body["people"].first["code"]
  end

  test "the last scan can be voided with a reason: the person is back to not arrived, and it is in the history" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "scan-1" } ] }, as: :json

    assert_difference -> { AuditLog.registro.count }, 1 do
      post register_checkins_path, as: :json, params: { checkins: [
        { kind: "void", client_token: "void-1", target_token: "scan-1", participant_id: @joven.id,
          reason: "otra_persona", detail: "Llegó su hermano con el gafete" } ] }
    end

    assert_equal "voided", response.parsed_body["results"].first["status"]
    assert_equal 0, response.parsed_body["arrived"]
    assert_not @joven.reload.arrived?
    log = AuditLog.registro.sole
    assert_equal @joven.id, log.target_id
    assert_equal "Anuló la llegada de #{@joven.full_name} (No era la persona: Llegó su hermano con el gafete)", log.summary
  end

  test "a scan and its void taken without signal arrive together and cancel out" do
    post register_checkins_path, as: :json, params: { checkins: [
      { participant_id: @joven.id, client_token: "offline-scan" },
      { kind: "void", client_token: "offline-void", target_token: "offline-scan", participant_id: @joven.id, reason: "escaneo_incorrecto" } ] }

    assert_equal %w[registered voided], response.parsed_body["results"].map { |r| r["status"] }
    assert_equal 0, Checkin.count
    assert_match(/\(Escaneo incorrecto\)\z/, AuditLog.registro.sole.summary)
  end

  test "voiding a scan that found the person already in never removes the real arrival" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "real" } ] }, as: :json
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "impostor" } ] }, as: :json

    post register_checkins_path, as: :json, params: { checkins: [
      { kind: "void", client_token: "v", target_token: "impostor", participant_id: @joven.id, reason: "otra_persona" } ] }

    assert_equal "void_missing", response.parsed_body["results"].first["status"]
    assert @joven.reload.arrived?
  end

  test "a record from the recent list is voided by its id, and the list offers it" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "x" } ] }, as: :json
    checkin = Checkin.sole

    get checkins_path
    assert_select "[data-recent-record='#{checkin.id}'] button[data-action='checkin-scanner#askVoid'][data-record-id='#{checkin.id}']", text: "Anular"
    assert_select "dialog[data-void-dialog] [data-void-reason]", 3

    post register_checkins_path, as: :json, params: { checkins: [ { kind: "void", client_token: "v", record_id: checkin.id, participant_id: @joven.id, reason: "otro" } ] }
    assert_not @joven.reload.arrived?
  end

  test "a void needs a reason from the list" do
    post register_checkins_path, params: { checkins: [ { participant_id: @joven.id, client_token: "x" } ] }, as: :json

    post register_checkins_path, as: :json, params: { checkins: [ { kind: "void", client_token: "v", target_token: "x", reason: "porque si" } ] }

    assert_equal "invalid", response.parsed_body["results"].first["status"]
    assert @joven.reload.arrived?
  end

  test "full access sees the training's progress by group, and every scan or void updates it live" do
    training = Training.create!(name: "Primeros auxilios", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(training))
    counselor = participants(:maria)
    logistics = Participant.create!(first_name: "Sergio", last_name: "Logística", age: 30, gender: "H", rol: "logistica",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
    reserved = Participant.create!(first_name: "Rita", last_name: "Reserva", age: 26, gender: "M", rol: "consejero",
                                   stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
    reserved.reserve!
    counselors = Participant.consejero.count

    get checkins_path(training_id: training.id)
    assert_select "[data-staff-progress]"
    assert_select "turbo-cable-stream-source[signed-stream-name='#{Turbo::StreamsChannel.signed_stream_name([ training, :staff_progress ])}']"
    assert_select "[data-progress-group='consejeros'] [data-progress-attended]", text: "0"
    assert_select "[data-progress-group='consejeros'] [data-progress-expected]", text: counselors.to_s
    assert_select "[data-progress-group='logistica'] [data-progress-missing]", text: /Sergio Logística/
    assert_not_includes css_select("[data-staff-progress]").text, "Rita", "los de reserva no cuentan"
    assert_select "[data-controller~='expand-panel'] > #staff_progress [data-expand-toggle][data-action='expand-panel#toggle']"

    streams = perform_enqueued_jobs do
      capture_turbo_stream_broadcasts([ training, :staff_progress ]) do
        post register_checkins_path(training_id: training.id), as: :json, params: { checkins: [
          { participant_id: counselor.id, client_token: "c1" }, { participant_id: logistics.id, client_token: "l1" } ] }
      end
    end
    assert_equal 1, streams.size, "una actualización por tanda"
    assert_equal [ "replace", "staff_progress" ], [ streams.first["action"], streams.first["target"] ]
    card = Nokogiri::HTML(streams.first.to_html)
    assert_equal "1", card.at("[data-progress-group='consejeros'] [data-progress-attended]").text
    assert_includes card.at("[data-progress-group='logistica']").text, "Completo"

    assert_turbo_stream_broadcasts [ training, :staff_progress ], count: 1 do
      perform_enqueued_jobs do
        post register_checkins_path(training_id: training.id), as: :json, params: { checkins: [
          { kind: "void", client_token: "v", target_token: "l1", participant_id: logistics.id, reason: "otro" } ] }
      end
    end
    again = perform_enqueued_jobs do
      capture_turbo_stream_broadcasts([ training, :staff_progress ]) do
        post register_checkins_path(training_id: training.id), as: :json, params: { checkins: [ { participant_id: counselor.id, client_token: "c2" } ] }
      end
    end
    assert_empty again
  end

  test "only full access sees the training's progress, and the arrival has none" do
    training = Training.create!(name: "Primeros auxilios", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(training))
    area = LogisticsArea.create!(name: "Registro", checkin: true)
    registrar = Participant.create!(first_name: "Rosa", last_name: "Registro", age: 30, gender: "M", rol: "logistica",
                                    stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m", logistics_area: area)
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Registro1!", participant: registrar))

    get checkins_path(training_id: training.id)
    assert_response :success
    assert_select "[data-staff-progress]", false
    assert_select "turbo-cable-stream-source[signed-stream-name='#{Turbo::StreamsChannel.signed_stream_name([ training, :staff_progress ])}']", false

    sign_in_as(users(:one))
    ScanWindow.activate!(ScanWindow.arrival)
    get checkins_path
    assert_select "[data-staff-progress]", false
  end

  test "voiding a training attendance only touches that training" do
    training = Training.create!(name: "Primeros auxilios", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(training))
    staff = participants(:maria)
    Checkin.register(participant: @joven, recorded_by: nil, client_token: "llegada")

    post register_checkins_path(training_id: training.id), params: { checkins: [ { participant_id: staff.id, client_token: "t1" } ] }, as: :json
    post register_checkins_path(training_id: training.id), as: :json, params: { checkins: [
      { kind: "void", client_token: "v", target_token: "t1", participant_id: staff.id, reason: "escaneo_incorrecto" } ] }

    assert_equal 0, training.attendances.count
    assert_equal 1, Checkin.count, "the arrival is a different registry"
    assert_match(/Anuló la asistencia a Primeros auxilios/, AuditLog.registro.sole.summary)
  end

  test "opened from a training, the scanner goes back to it, also after a scanned ficha" do
    training = Training.create!(name: "Primeros auxilios", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(training))
    origin = agenda_training_path(training)

    get checkins_path(training_id: training.id, volver: origin)
    assert_select "a[data-page-back-mobile][href='#{origin}']", text: "Primeros auxilios"

    get checkins_roster_path(training_id: training.id, volver: origin), headers: { "Accept" => "application/json" }
    card_url = response.parsed_body["people"].first["url"]
    assert_includes card_url, CGI.escape(checkins_path(training_id: training.id, volver: origin))
  end

  test "from the list of trainings the way back is called Capacitaciones" do
    training = Training.create!(name: "Primeros auxilios", held_on: Date.current)
    ScanWindow.activate!(ScanWindow.for(training))

    get checkins_path(volver: agenda_trainings_path)
    assert_redirected_to checkins_path(training_id: training.id, volver: agenda_trainings_path)
    follow_redirect!
    assert_select "a[data-page-back-mobile][href='#{agenda_trainings_path}']", text: "Capacitaciones"
  end
end
