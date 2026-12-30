require "test_helper"

class DayShiftsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @day = Rails.configuration.x.event_start_on
    @lunch, @class, @staff, @dinner = [
      [ "Almuerzo", "12:00", "13:00" ], [ "Clase", "13:10", "14:00" ], [ "Reunión de logística", "13:10", "13:30", %w[logistica] ], [ "Cena", "18:00", "19:00" ]
    ].map { |title, from, to, roles| activity(title, from, to, roles: roles) }
    @tomorrow = activity("Mañana", "13:00", "14:00", day: @day + 1)
    sign_in_as(users(:one))
  end

  test "the activity and what follows move together with a single alert" do
    assert_difference -> { Alert.count }, 1 do
      shift(@lunch, minutos: 15, motivo: "Llegó tarde la comida")
    end

    assert_redirected_to agenda_path(date: @day, view: "dia")
    assert_equal [ "12:15", "13:25", "13:25", "18:15" ], starts(@lunch, @class, @staff, @dinner)
    assert_equal "13:00", starts(@tomorrow).first
    alert = Alert.recent.first
    assert_equal "El horario se atrasa 15 minutos", alert.title
    assert alert.audience_todos? && alert.source_agenda?
    assert_match "Llegó tarde la comida", alert.body
    assert_match "Clase empieza 1:25 pm", alert.body
    assert_no_match "logística", alert.body, "a todos no se les nombra lo que es solo de un rol"
    assert_match "Atrasó 15 minutos", AuditLog.agenda.recent.first.summary
  end

  test "what comes before stays, and what must not move stays and is said" do
    shift(@class, minutos: 10, fijas: [ @dinner.id ])

    assert_equal [ "12:00", "13:20", "13:20", "18:00" ], starts(@lunch, @class, @staff, @dinner)
    assert_match "Se queda a su hora: Cena, 6:00 pm", Alert.recent.first.body
  end

  test "an activity in progress only ends later, and what already started stays" do
    travel_to Time.zone.parse("#{@day} 13:15") do
      sign_in_as(users(:one))
      shift(@class, minutos: 10)
      assert_equal [ "13:10", "13:10", "18:10" ], starts(@class, @staff, @dinner)
      assert_equal "14:10", @class.reload.ends_at.strftime("%H:%M")
      assert_match "Clase termina 2:10 pm", Alert.recent.first.body
    end
  end

  test "only the roles of what moves are alerted" do
    shift(@staff, minutos: 5, fijas: [ @class.id, @dinner.id ])
    alert = Alert.recent.first
    assert_equal [ "por_roles", %w[logistica] ], [ alert.audience, alert.target_roles ]
  end

  test "sending the same preview twice shifts the day once" do
    digest = digest_for(@lunch)
    2.times { post day_shift_path, params: { desde: @lunch.id, minutos: 10, sentido: "atrasar", huella: digest } }

    assert_equal "12:10", starts(@lunch).first
    assert_match "El horario cambió", flash[:alert]
  end

  test "nothing goes past midnight" do
    late = activity("Vigilia", "23:30", "23:50")
    get day_shift_path(desde: late.id, minutos: 45)
    assert_select "[role=alert]", text: /después de medianoche/
    assert_select "button[disabled]", text: /Atrasar 45 minutos/
    assert_no_difference(-> { Alert.count }) { shift(late, minutos: 45) }
    assert_equal "23:30", starts(late).first
  end

  test "a clash that wasn't there is warned" do
    get day_shift_path(desde: @lunch.id, minutos: 15, fijas: [ @class.id ])
    assert_select "[data-shift-row]", text: /Almuerzo.*Se cruza con «Clase»/m
    get day_shift_path(desde: @lunch.id, minutos: 15)
    assert_select "[data-shift-row]", text: /Se cruza/, count: 0
  end

  test "whoever doesn't manage the agenda can't open it" do
    counselor = Participant.create!(first_name: "Ana", last_name: "Prueba", age: 16, stake: "bello_horizonte", ward: "la_rotonda",
                                shirt_number: "m", gender: "M", rol: "consejero")
    sign_in_as(User.create!(email_address: "ana@example.com", password: "Prueba123!", participant: counselor))
    get day_shift_path(desde: @lunch.id)
    assert_redirected_to agenda_path
    post day_shift_path, params: { desde: @lunch.id, minutos: 10 }
    assert_equal "12:00", starts(@lunch).first
  end

  private
    def activity(title, from, to, day: @day, roles: nil)
      Activity.create!(title: title, category: :actividad, date: day.to_s, start_time: from, end_time: to,
                       audience: roles ? :por_roles : :todos, target_roles: roles || [])
    end

    def starts(*activities)
      activities.map { |activity| activity.reload.starts_at.strftime("%H:%M") }
    end

    def digest_for(from, **options)
      get day_shift_path(desde: from.id, minutos: 10, **options)
      css_select("input[name=huella]").first["value"]
    end

    def shift(from, **options)
      digest = digest_for(from, **options.except(:motivo))
      post day_shift_path, params: { desde: from.id, minutos: 10, sentido: "atrasar", huella: digest, **options }
    end
end
