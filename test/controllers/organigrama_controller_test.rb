require "test_helper"

class OrganigramaControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:one))
    @director = create_participant("Roberto", "director", "H")
    @coordinator = create_participant("Marta", "coordinador", "M")
    @second_coordinator = create_participant("Iván", "coordinador", "H")
    @auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company = Company.create!(name: "Alfa 3", auxiliar_company: @auxiliar_company)
    @company.memberships.create!(participant: participants(:maria))
    participants(:juan).update!(company: @company)
    Company.create!(name: "Compañía Suelta")
    create_participant("Lucía", "director_logistica", "M")
    create_participant("Sergio", "logistica", "H", logistics_area: LogisticsArea.create!(name: "Tecnología"))
  end

  test "general view renders the whole hierarchy from real records" do
    get organigrama_path

    assert_response :success
    [ "Roberto Prueba", "Auxiliar Alfa", "Marta Prueba", "Iván Prueba", "Alfa 3", "María García", "Compañía Suelta", "Lucía Prueba", "Sergio Prueba" ].each do |text|
      assert_includes response.body, text
    end
    assert_select "[data-company-id='#{@company.id}'] [data-jovenes-count='1']"
    assert_select "[data-logistics-area='Tecnología']", text: /Sergio Prueba/
    assert_select "a[href^='#{company_path(@company)}?return_to=']", text: /Ver compañía/
  end

  test "a consejero asistente shows in their auxiliary company; one without a branch hangs from coordination" do
    @auxiliar_company.memberships.create!(participant: create_participant("Ana", "consejero_asistente", "M"))
    create_participant("Beto", "consejero_asistente", "H")
    get organigrama_path

    assert_select "[data-org-chart-target='viewport'] [data-node='auxiliar'] [data-node='asistentes-rama']", text: /Ana Prueba/
    assert_select "[data-org-chart-target='viewport'] [data-node='coordinacion'] + ul [data-node='asistentes']", text: /Beto Prueba/
    assert_select "[data-org-chart-target='viewport'] [data-node='asistentes']", text: /Ana Prueba/, count: 0
  end

  test "general view heads both branches with the director couple inside the pan and zoom canvas" do
    get organigrama_path

    assert_select "[data-controller='org-chart'] [data-org-chart-target='viewport']" do
      assert_select "[data-node='direccion']", 1
      assert_select "[data-node='coordinacion']", 1
      assert_select "[data-node='logistica']", 1
      assert_select "[data-node='auxiliar']", text: /Auxiliar Alfa/
      assert_select "button[data-action='org-chart#fit']"
    end
  end

  test "companies start collapsed under their auxiliary company, with a toggle for each branch and one for all" do
    get organigrama_path

    branch = "branch-#{@auxiliar_company.id}"
    assert_select "ul.org-stack##{branch}[hidden] [data-company-id='#{@company.id}']"
    assert_select "button[data-action='org-chart#toggleBranch'][aria-controls='#{branch}'][aria-expanded='false']"
    assert_select "button[data-action='org-chart#toggleAll']", text: /Mostrar compañías/

    # El teléfono no tiene lienzo, pero sus ramas se abren y cierran igual.
    mobile_branch = "branch-mobile-#{@auxiliar_company.id}"
    assert_select "[data-controller='org-branches'] ##{mobile_branch}[hidden] [data-company-id='#{@company.id}']"
    assert_select "button[data-action='org-branches#toggleBranch'][aria-controls='#{mobile_branch}'][aria-expanded='false']"
    assert_select "button[data-action='org-branches#toggleAll']", text: /Mostrar compañías/
  end

  test "the logistics view keeps the directors at the head and drops the companies branch" do
    get organigrama_path(scope: "logistica")

    assert_select "[data-org-view='logistica'][aria-current='page']"
    assert_select "[data-org-view='companias']", 0
    assert_includes response.body, "Roberto Prueba"
    assert_includes response.body, "Sergio Prueba"
    refute_includes response.body, "Alfa 3"
  end

  test "an unknown view falls back to the full chart" do
    get organigrama_path(scope: "otra")

    assert_select "[data-org-view='todo'][aria-current='page']"
    assert_includes response.body, "Sergio Prueba"
    assert_includes response.body, "Alfa 3"
  end

  test "mi compañía narrows to the signed-in counselor's chain" do
    sign_out
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)))

    get organigrama_path(scope: "mi_compania")

    assert_response :success
    assert_includes response.body, "Alfa 3"
    assert_includes response.body, "Auxiliar Alfa"
    assert_includes response.body, "Roberto Prueba"
    refute_includes response.body, "Compañía Suelta"
    refute_includes response.body, "Sergio Prueba"
  end

  test "mi compañía works for the second coordinator too" do
    sign_out
    sign_in_as(User.create!(email_address: "ivan@fsy.com", password: "Coordina1!", participant: @second_coordinator))

    get organigrama_path(scope: "mi_compania")

    assert_includes response.body, "Alfa 3"
    refute_includes response.body, "Compañía Suelta"
  end

  test "mi compañía works for a joven through their assigned company" do
    CompanyReveal.open_to_jovenes!
    sign_out
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))

    get organigrama_path(scope: "mi_compania")

    assert_includes response.body, "Alfa 3"
    refute_includes response.body, "Compañía Suelta"
  end

  test "mi compañía explains when the account has no company" do
    get organigrama_path(scope: "mi_compania")

    assert_response :success
    assert_includes response.body, "no está asignada a ninguna compañía"
  end

  private

  def create_participant(first_name, rol, gender, **attributes)
    Participant.create!(first_name: first_name, last_name: "Prueba", age: 40, stake: "bello_horizonte",
                        ward: "la_rotonda", shirt_number: "m", gender: gender, rol: rol, **attributes)
  end
end
