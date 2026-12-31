require "test_helper"

class PreparationReminderTest < ActiveSupport::TestCase
  setup do
    Participant.where(rol: User::PREPARER_ROLES).find_each(&:destroy!)
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Noche de hogar", category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00",
                                 task_lines: "Elegir los juegos\nInvitar a orar")
    company = Company.create!(name: "Prueba", number: 990)
    @carla = person("Carla", "consejero", "M", company_id: company.id)
    @pedro = person("Pedro", "consejero", "H", company_id: company.id)
    @ana = person("Ana", "auxiliar", "M")
  end

  test "the night before, each company and each auxiliar hears once what's missing" do
    TaskCheck.mark(@activity.tasks.first, @carla, true)

    alerts = PreparationReminder.send_for_tomorrow(@day - 1)
    shared = alerts.find { |alert| alert.recipient_ids.include?(@carla.id) }
    assert_equal [ @carla.id, @pedro.id ].sort, shared.recipient_ids.sort
    assert_equal "Para mañana falta preparar 1 cosa", shared.title
    assert_equal "Noche de hogar: Invitar a orar", shared.body
    assert shared.source_preparacion?
    assert_equal "/agenda?date=#{@day}&view=dia", shared.link_path
    assert_equal "Para mañana falta preparar 2 cosas", alerts.find { |alert| alert.recipient_ids == [ @ana.id ] }.title

    assert_empty PreparationReminder.send_for_tomorrow(@day - 1)
  end

  test "whoever has everything ready, and activities for other roles, get nothing" do
    @activity.tasks.each { |task| [ @carla, @ana ].each { |person| TaskCheck.mark(task, person, true) } }
    Activity.create!(title: "Montaje", category: :actividad, date: @day.to_s, start_time: "08:00", end_time: "09:00",
                     audience: :por_roles, target_roles: [ "logistica" ], task_lines: "Traer mesas")
    assert_empty PreparationReminder.send_for_tomorrow(@day - 1)
  end

  test "the joven who gives tomorrow's devotional is told, unless they left the company" do
    company = @carla.company
    juan = person("Juan", "joven", "H", company_id: company.id)
    devotional = Activity.create!(title: "Devocional matutino", category: :devocional, date: @day.to_s, start_time: "05:45", end_time: "06:00", company_lead: :joven)
    CompanyLeads.new(company).choose(devotional, juan.id)

    alert = PreparationReminder.new(@day).alerts.find { |sent| sent.recipient_ids == [ juan.id ] }
    assert_equal "Mañana te toca: Devocional matutino", alert.title

    juan.update!(company_id: nil)
    assert_empty PreparationReminder.new(@day).alerts.select { |sent| sent.recipient_ids == [ juan.id ] }
  end

  test "outside the event there's nothing to say" do
    assert_empty PreparationReminder.send_for_tomorrow(@day - 30)
  end

  test "the manual's agenda brings its lists, and never touches one already written" do
    EventAgenda.new.create
    games = Activity.find_by!(title: "Juegos de la noche de hogar")
    assert_equal EventAgenda::PREPARATION["Juegos de la noche de hogar"], games.tasks.map(&:text)
    assert_equal 0, EventAgenda.load_preparation
    assert games.company_lead_consejeros?
    assert Activity.where(title: "Devocional matutino del participante").all?(&:company_lead_joven?)
    assert_empty EventAgenda::COMPANY_LEADS.values.flatten - Activity.pluck(:title)
    assert_equal [ Rails.configuration.x.event_start_on ], Activity.where(staff_only_meal: true).map(&:day)
  end

  private
    def person(name, rol, gender, **attributes)
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, **attributes)
    end
end
