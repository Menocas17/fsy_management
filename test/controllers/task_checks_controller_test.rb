require "test_helper"

class TaskChecksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @day = Rails.configuration.x.event_start_on
    @activity = Activity.create!(title: "Noche de hogar", category: :actividad, date: @day.to_s, start_time: "18:00", end_time: "19:00",
                                 task_lines: "Elegir los juegos\nInvitar a un joven a orar")
    @task = @activity.tasks.first
    @company = Company.create!(name: "Prueba", number: 990)
    @carla = person("Carla", "consejero", "M", company_id: @company.id)
    @pedro = person("Pedro", "consejero", "H", company_id: @company.id)
  end

  test "both counselors of a company share the list" do
    sign_in_as account(@carla)
    mark true
    assert_response :success
    assert_equal true, response.parsed_body["done"]

    sign_in_as account(@pedro)
    get agenda_activity_path(@activity)
    assert_select "[data-preparation-list] input[checked]", 1
    assert_select "[data-preparation-list]", text: /Carla/
    mark false
    assert_equal [ false ], TaskCheck.pluck(:done)
  end

  test "each auxiliar keeps their own list, and another company doesn't see it" do
    sign_in_as account(person("Ana", "auxiliar", "M"))
    mark true
    sign_in_as account(person("Luis", "auxiliar", "H"))
    get agenda_path(date: @day, view: "dia")
    assert_select "[data-day-preparation] input[type=checkbox]", 2
    assert_select "[data-day-preparation] input[checked]", false
  end

  test "a joven never sees nor marks it" do
    sign_in_as account(person("Juan", "joven", "H"))
    get agenda_activity_path(@activity)
    assert_no_match "Elegir los juegos", response.body
    assert_no_difference(-> { TaskCheck.count }) { mark true }
  end

  test "whoever manages the agenda reads the list without boxes, and it can't be marked" do
    sign_in_as users(:one)
    get agenda_activity_path(@activity)
    assert_select "[data-preparation-list] li", 2
    assert_select "[data-preparation-list] input", false
    mark true
    assert_response :forbidden
  end

  test "«Ver como» only looks" do
    sign_in_as users(:one)
    post view_as_path, params: { participant_id: @carla.id }
    get agenda_activity_path(@activity)
    assert_select "[data-preparation-list] input[disabled]", 2
    assert_no_difference(-> { TaskCheck.count }) { mark true }
  end

  test "changing only the list sends no alert and keeps what was marked" do
    TaskCheck.mark(@task, @carla, true)
    sign_in_as users(:one)
    assert_no_difference -> { Alert.count } do
      patch activity_path(@activity), params: { activity: { title: @activity.title, task_lines: "Traer sillas\r\n- Elegir los juegos\r\n" } }
    end
    assert_equal [ "Traer sillas", "Elegir los juegos" ], @activity.reload.tasks.map(&:text)
    assert @task.reload.checks.sole.done
    assert_equal "Actualizó la lista de preparación de «Noche de hogar»", AuditLog.agenda.recent.first.summary

    assert_no_difference -> { AuditLog.count } do
      patch activity_path(@activity), params: { activity: { title: @activity.title, task_lines: "Traer sillas\r\nElegir los juegos" } }
    end
  end

  test "a removed task tells the phone it's gone" do
    sign_in_as account(@carla)
    @activity.update!(task_lines: "")
    mark true
    assert_response :not_found
  end

  private
    def mark(done)
      put task_check_path(@task), params: { done: done }, as: :json
    end

    def person(name, rol, gender, **attributes)
      Participant.create!(first_name: name, last_name: "Prueba", age: 20, stake: "bello_horizonte", ward: "la_rotonda",
                          shirt_number: "m", gender: gender, rol: rol, **attributes)
    end

    def account(participant)
      User.create!(email_address: "#{participant.first_name.downcase}@example.com", password: "Prueba123!", participant: participant)
    end
end
