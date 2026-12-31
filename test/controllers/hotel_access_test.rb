require "test_helper"

class HotelAccessTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @hotel = User.create!(hotel_name: "Recepción", email_address: "recepcion@hotel.test", password: User.random_password)
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
    Room.find_by!(number: "019").purpose_fuera_de_uso!
    BedHold.create!(room: Room.find_by!(number: "020"), name: "Visita Reservada")
    @joven = Participant.new(first_name: "Zoraida", last_name: "Secreta", rol: "joven", gender: "M", room: "018")
    @joven.save!(validate: false)
    @day = Rails.configuration.x.event_start_on
    @lunch = activity("Almuerzo", 12, category: :comida)
    @party = activity("Fiesta", 19, hotel_notes: "200 sillas", logistics_notes: "Nota interna", youth_notes: "Solo jóvenes")
    @class = activity("Clase", 14)
  end

  test "a hotel account only opens its own pages" do
    sign_in_as @hotel

    [ dashboard_path, participants_path, participant_path(@joven), rooms_path, room_map_path, room_map_room_path("018"), companies_path,
      infirmary_visits_path, reports_path, document_submissions_path, audit_logs_path, settings_path, notifications_path, search_path(q: "Zoraida"),
      accesses_path, page_visits_path, hotel_accounts_path, participant_document_photo_path(@joven), offline_pages_path ].each do |path|
      get path
      assert_redirected_to agenda_path, path
    end
    post direct_uploads_path, params: { blob: { content_type: "image/png", byte_size: 10, filename: "a.png", checksum: "x" } }, as: :json
    assert_response :forbidden
  end

  test "every controller stays closed to the hotel unless it is listed here" do
    Rails.application.eager_load!
    open = ApplicationController.descendants.select { |controller| controller.hotel_actions == :all || controller.hotel_actions.any? }
    assert_equal %w[ActivityNotesController AgendaController AgendaPlacesController Hotel::BaseController Hotel::GuestsController Hotel::MapsController Hotel::MealScansController Hotel::MealsController Hotel::SummariesController PageVisitsController SessionsController VideoTutorialsController ViewAsController], open.map(&:name).sort
  end

  test "the hotel sees the whole agenda in the app's own menu, with only its notes" do
    @party.responsibles << Participant.new(first_name: "Rosa", last_name: "Encargada", rol: "logistica", gender: "M").tap { |person| person.save!(validate: false) }
    sign_in_as @hotel
    get agenda_path(date: @day, view: "dia", activity_id: @party.id)

    assert_response :success
    [ @lunch, @party, @class ].each { |shown| assert_select "[data-activity-id='#{shown.id}']" }
    assert_select "[data-hotel-mark]"
    assert_no_match(/Nota interna|Solo jóvenes|Rosa Encargada|Capacitaciones/, response.body)
    assert_select "[data-bottom-nav] a", 5
    assert_select "a[href='#{settings_path}'], a[href='#{notifications_path}'], meta[name=push-subscription-url], [data-controller=offline]", 0

    @party.update!(description: "Texto del manual", headcount: true, company_lead: :consejeros)
    get agenda_activity_path(@party), headers: { "Turbo-Frame" => "x" }
    assert_select "[data-role-note]", 1
    assert_select "[data-role-note=hotel]", text: /200 sillas/
    assert_select "[data-manual-sections], [data-headcount], [data-activity-lead]", 0
    assert_no_match(/Nota interna|Solo jóvenes|Rosa Encargada|Texto del manual|Alerta enviada/, response.body)
  end

  test "the hotel's own notes are shared by its accounts and nobody else reads them" do
    kitchen = User.create!(hotel_name: "Cocina", email_address: "cocina@hotel.test", password: User.random_password)
    sign_in_as @hotel
    assert_no_difference -> { AuditLog.count } do
      put activity_note_path(@party), params: { note_text: "Poner el salón a las 5", base: "" }, as: :json
    end
    assert_response :success
    version = response.parsed_body["version"]

    sign_in_as kitchen
    get agenda_activity_path(@party)
    assert_select "[data-own-note] textarea", text: "Poner el salón a las 5"
    put activity_note_path(@party), params: { note_text: "Cambiado", base: version }, as: :json
    put activity_note_path(@party), params: { note_text: "Desde otro turno", base: version }, as: :json
    assert_equal "Cambiado\n\nDesde otro turno", ActivityNote.of_the_hotel.sole.body

    [ kitchen, @hotel ].each(&:destroy!)
    assert_equal 1, ActivityNote.of_the_hotel.count

    sign_in_as users(:one)
    get agenda_activity_path(@party)
    assert_no_match "Cambiado", response.body
    post view_as_path, params: { hotel: 1 }
    get agenda_activity_path(@party)
    assert_no_match "Cambiado", response.body
    assert_select "[data-own-note]", 0
  end

  test "the hotel opens an activity's place on the map" do
    @party.update!(location: "Salón Nicaragua")
    sign_in_as @hotel
    get agenda_activity_map_path(@party)
    assert_response :success
    get agenda_places_path
    assert_redirected_to agenda_path
  end

  test "the agenda says how long each activity lasts" do
    @class.update!(ends_at: @class.starts_at + 75.minutes)
    assert_equal [ "1\u00A0h", "1\u00A0h\u00A015\u00A0min" ], [ @lunch, @class ].map(&:duration_label)
    assert_equal "45\u00A0min", Activity.new(starts_at: @class.starts_at, ends_at: @class.starts_at + 45.minutes).duration_label

    sign_in_as users(:one)
    %w[dia semana].each do |view|
      get agenda_path(date: @day, view: view)
      assert_select "[data-activity-id='#{@class.id}']", text: /1\u00A0h\u00A015\u00A0min/
    end
  end

  test "the summary counts meals, diets and beds without naming anyone" do
    @joven.update_columns(medical_info: { diet: "Celíaca" })
    sign_in_as @hotel
    get hotel_summary_path

    assert_select "[data-meal='#{@lunch.id}']", text: /1 dieta especial.*#{Participant.coming.count}\s+platos/m
    assert_select "[data-hall=A1]", text: /2 de 3\s+2 de 12\s+10/
    assert_no_match(/Zoraida|Celíaca|Visita Reservada/, response.body)
  end

  test "a meal counts whoever eats, not whom the activity alerts" do
    everyone, staff = Participant.coming.count, Participant.coming.staff.count
    @lunch.update!(audience: :por_roles, target_roles: %w[director])
    sunday = activity("Cena", 17, category: :comida, day: Rails.configuration.x.staff_start_on, audience: :por_roles, target_roles: %w[director])
    saturday = activity("Almuerzo final", 12, category: :comida, day: Rails.configuration.x.agenda_end_on)

    sign_in_as users(:one)
    assert_no_difference "Alert.count" do
      patch activity_path(saturday), params: { activity: { staff_only_meal: "1" } }
    end
    assert_match "solo el staff", AuditLog.order(:created_at).last.summary

    sign_in_as @hotel
    get hotel_summary_path
    assert_not_equal everyone, staff
    { @lunch => everyone, sunday => staff, saturday => staff }.each do |meal, people|
      assert_select "[data-meal='#{meal.id}'] [data-meal-people]", text: people.to_s
    end
    assert_select "[data-meal]", text: /Solo staff/, count: 2
  end

  test "the superadmin looks at the app as the hotel, and only looks" do
    sign_in_as users(:one)
    get dashboard_path
    assert_select "[data-view-as-roles] form", text: "Hotel" do
      assert_select "input[name=hotel]"
    end
    post view_as_path, params: { hotel: 1 }
    assert_redirected_to agenda_path
    get agenda_activity_path(@party)
    assert_select "[data-hotel-notes-preview]"
    get hotel_guests_path
    assert_select "[data-view-as-banner]", text: /Hotel/
    get participants_path
    assert_redirected_to agenda_path
    delete view_as_path
    get participants_path
    assert_response :success
  end

  test "the hotel map counts beds without saying whose they are" do
    sign_in_as @hotel
    get hotel_map_path
    assert_select "polygon[data-room='018'][data-state=staff]"
    assert_select "polygon[data-room='020'][data-state=staff]"
    assert_select "polygon[data-room='017'][data-state=empty]"
    assert_select "polygon[data-room='019'][data-state=off]"
    pages = [ response.body ]

    get hotel_map_room_path("018"), headers: { "Turbo-Frame" => "room_map_detail" }
    assert_select "[data-map-beds]", text: /1 de 4 camas/
    pages << response.body
    get hotel_map_search_path(q: "Zoraida")
    pages << response.body.gsub("«Zoraida»", "")
    get hotel_map_search_path(q: "18")
    assert_select "[data-room='018']"
    pages << response.body

    pages.each { |body| assert_no_match(/Zoraida|Secreta|Visita Reservada|Mujeres|Hombres|#{@joven.id}/, body) }
  end

  test "the hotel lists the jóvenes who come with name, document and room, and nothing else" do
    @joven.update_columns(identity_document: "0010203101000A", ward: 1, stake: 0, birth_date: Date.new(2010, 3, 2),
                          contact_info: { phone_number: "88887777" }, medical_info: { medical_information: "Asma" })
    absent = Participant.new(first_name: "Ausente", last_name: "Ruiz", rol: "joven", gender: "H", event_attendance: :no_asistira)
    adult = Participant.new(first_name: "Adulta", last_name: "Ruiz", rol: "consejero", gender: "M", room: "017")
    [ absent, adult ].each { |person| person.save!(validate: false) }
    sign_in_as @hotel

    get hotel_guests_path(q: "Zoraida")
    assert_select "[data-hotel-guest]", 1
    assert_select "[data-hotel-guest]", text: /Zoraida Secreta\s+001-020310-1000A\s+018/
    assert_no_match(/88887777|Asma|Ciudad Jard|Bello Horizonte|2010|#{@joven.id}/, css_select("main").to_html)
    assert_equal "no-store", response.headers["Cache-Control"]

    [ "018", "001-0203" ].each do |query|
      get hotel_guests_path(q: query)
      assert_select "[data-hotel-guest]", { text: /Zoraida/ }, query
    end
    %w[Ausente Adulta 017].each do |query|
      get hotel_guests_path(q: query)
      assert_select "[data-hotel-guest]", 0, query
    end
  end

  test "signing in lands on the agenda and removing the account shuts it out" do
    @hotel.update!(password: "Hotel-2027")
    post session_path, params: { email_address: @hotel.email_address, password: "Hotel-2027" }
    follow_redirect!
    assert_redirected_to agenda_path

    @hotel.destroy!
    get agenda_path
    assert_redirected_to new_session_path
  end

  test "whoever manages accounts creates, renews and removes them" do
    sign_in_as users(:one)
    assert_enqueued_emails 1 do
      post hotel_accounts_path, params: { user: { hotel_name: "Cocina", email_address: "cocina@hotel.test" } }
    end
    created = User.hotel.find_by!(hotel_name: "Cocina")
    old = created.password_digest
    assert_enqueued_emails(1) { patch hotel_account_path(created) }
    assert_not_equal old, created.reload.password_digest
    delete hotel_account_path(created)
    assert_not User.exists?(created.id)
    assert_equal %w[created destroyed reset], AuditLog.where(target_id: created.id).pluck(:action).sort

    post hotel_accounts_path, params: { user: { hotel_name: "", email_address: "x@hotel.test" } }
    assert_response :unprocessable_entity
    delete hotel_account_path(users(:one))
    assert_response :not_found
  end

  test "other staff neither open the hotel area nor its accounts" do
    counselor = Participant.new(first_name: "Carla", last_name: "Ruiz", rol: "consejero", gender: "M")
    counselor.save!(validate: false)
    sign_in_as User.create!(participant: counselor, email_address: "carla@fsy.test", password: User.random_password)
    [ hotel_summary_path, hotel_map_path, hotel_guests_path, hotel_accounts_path ].each do |path|
      get path
      assert_redirected_to dashboard_path
    end
  end

  test "a hotel account is never the superadmin nor a participant, and gets no alerts" do
    assert_not @hotel.superadmin? || @hotel.full_access? || @hotel.account_manager? || @hotel.agenda_manager?
    assert_equal "hotel", @hotel.rol
    assert_not User.new(hotel_name: "X", superadmin: true, email_address: "y@hotel.test", password: "Hotel-2027").valid?
    assert_not_includes Alert.new(audience: :todos).push_recipients, @hotel
    assert_not_includes Alert.new(audience: :por_roles, target_roles: %w[joven]).push_recipients, @hotel
  end

  test "the staff read the hotel's needs in the agenda, the jóvenes don't, and changing them sends no alert" do
    assert_includes @party.notes_for(Participant.new(rol: "consejero")).map { |note| note[:label] }, "Hotel"
    assert_not_includes @party.notes_for(Participant.new(rol: "joven")).map { |note| note[:label] }, "Hotel"

    sign_in_as users(:one)
    assert_no_difference -> { Alert.count } do
      patch activity_path(@party), params: { activity: { hotel_notes: "250 sillas" } }
    end
    assert_equal "250 sillas", @party.reload.hotel_notes
    assert_difference -> { Alert.count }, 1 do
      patch activity_path(@party), params: { activity: { hotel_notes: "300 sillas", location: "Piscina" } }
    end
    assert_no_match(/hotel/i, Alert.order(:created_at).last.body.to_s)
  end

  private
    def activity(title, hour, day: @day, **attributes)
      starts = day.in_time_zone.change(hour: hour)
      Activity.create!(title: title, category: :actividad, starts_at: starts, ends_at: starts + 1.hour, **attributes)
    end
end
