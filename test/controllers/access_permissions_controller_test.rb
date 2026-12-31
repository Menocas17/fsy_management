require "test_helper"

class AccessPermissionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @admin = users(:one)
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  def staff_account(rol, name: "Ana", **attributes)
    ficha = Participant.create!(first_name: name, last_name: "Prueba", gender: "M", rol: rol, age: 30, shirt_number: "m",
                                stake: "bello_horizonte", ward: "la_rotonda", **attributes)
    User.create!(email_address: "#{name.downcase}@fsy.com", password: "Prueba123!", participant: ficha)
  end

  test "the superadmin gives several accesses at once and takes them back, each time with one entry in Historial" do
    sign_in_as(@admin)

    assert_difference -> { AuditLog.where(category: "cuentas").count }, 1 do
      patch access_permission_path(@counselor), params: { accesos: %w[inventario agenda conteo] }
    end
    assert_equal %w[agenda inventario conteo], @counselor.reload.access_grants
    assert_match "le dio «Editar la agenda», «Usar el inventario» y «Conteo general»", AuditLog.recent.first.summary

    patch access_permission_path(@counselor), params: { accesos: %w[agenda] }
    assert_equal %w[agenda], @counselor.reload.access_grants
    assert_match "le quitó «Usar el inventario» y «Conteo general»", AuditLog.recent.first.summary

    assert_no_difference -> { AuditLog.count } do
      patch access_permission_path(@counselor), params: { accesos: %w[agenda] }
    end
  end

  test "what the role gives isn't stored, and an unknown or unlendable access is ignored" do
    logistica = staff_account(:logistica)
    sign_in_as(@admin)

    patch access_permission_path(logistica), params: { accesos: %w[inventario enfermeria aprobar superadmin cuartos] }

    assert_equal %w[cuartos], logistica.reload.access_grants
  end

  test "nobody else manages accesses, not even a director or full access given by hand" do
    @counselor.update!(access_grants: AccessCatalog::KEYS)
    [ @counselor, staff_account(:director) ].each do |user|
      sign_in_as(user)
      [ access_permissions_path, access_permission_path(@counselor), access_roles_path ].each do |path|
        get path
        assert_redirected_to dashboard_path
      end
      patch access_permission_path(user), params: { accesos: [] }
      assert_redirected_to dashboard_path
    end
    assert_equal AccessCatalog::KEYS, @counselor.reload.access_grants
  end

  test "a joven never holds an access, not even forced in the database" do
    joven = User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan))
    sign_in_as(@admin)
    patch access_permission_path(joven), params: { accesos: %w[total] }
    assert_response :not_found

    joven.update_column(:access_grants, AccessCatalog::KEYS)
    AccessCatalog::ITEMS.each { |item| refute item.held_by?(joven), item.key }
  end

  test "the list puts first whoever has accesses given by hand and filters by name, role and access" do
    auxiliar = staff_account(:auxiliar, name: "Zoila")
    auxiliar.update!(access_grants: %w[conteo])
    sign_in_as(@admin)

    get access_permissions_path
    assert_select "[data-access-person]", 2
    assert_select "li[data-access-person='#{auxiliar.id}']:first-child", text: /Conteo general/

    get access_permissions_path(query: "maria garcia")
    assert_select "[data-access-person='#{@counselor.id}']"
    assert_select "[data-access-person='#{auxiliar.id}']", 0
    get access_permissions_path(acceso: "conteo", rol: "auxiliar")
    assert_select "[data-access-person]", 1
  end

  test "a person's page tells apart what comes from the role, from another access and by hand, and shows their menu" do
    @counselor.update!(access_grants: %w[registro])
    sign_in_as(@admin)

    get access_permission_path(@counselor)

    assert_response :success
    assert_select "[data-access-item='registro'][data-access-state='granted'] input[checked]"
    assert_select "[data-access-item='documentos'][data-access-state='included']", text: /Ya viene en «Registro»/
    assert_select "[data-access-item='conteo'][data-access-state='partial']"
    assert_select "[data-access-item='cuartos'][data-access-state='none']"
    assert_select "[data-access-menu] li", text: /Registro/
    assert_select "[data-access-menu] li", text: /Historial/, count: 0
    assert_select "header a[href='#{access_permissions_path}']"

    get access_permission_path(staff_account(:logistica))
    assert_select "[data-access-item='inventario'][data-access-state='role'] input", 0
  end

  test "the role table comes from the real permissions, areas included, and never names the special room rules" do
    LogisticsArea.create!(name: "Mesa de llegada", checkin: true)
    sign_in_as(@admin)

    get access_roles_path

    assert_response :success
    assert_select "[data-access-row='cuartos'] [data-access-cell='director_logistica'][data-access-state='yes']"
    assert_select "[data-access-row='cuartos'] [data-access-cell='consejero'][data-access-state='no']"
    assert_select "[data-access-row='registro'] [data-access-cell='logistica'][data-access-state='area']", text: /Mesa de llegada/
    refute_match(/reglas especiales/i, response.body)
  end

  test "each access opens its module, and taking it back closes it" do
    pages = { "documentos" => document_submissions_path, "autorregistro" => self_registrations_path, "cargar" => new_participant_import_path,
              "agenda" => new_activity_path, "alertas" => new_alert_path, "inventario" => inventories_path, "inventarios" => new_inventory_path,
              "finanzas" => finances_path, "gastos" => new_expense_path, "cuartos" => room_conditions_path, "areas" => logistics_areas_path,
              "conteo" => night_attendances_path, "asignaciones" => new_participant_assignment_path(participants(:juan)),
              "reportes" => participants_reports_path, "historial" => audit_logs_path, "preparacion" => event_readiness_path,
              "registro" => checkins_path, "contenido" => new_video_path }
    sign_in_as(@counselor)

    pages.each do |key, path|
      @counselor.update!(access_grants: [])
      get path
      assert_response :redirect, "#{key} opens without the access"
      @counselor.update!(access_grants: [ key ])
      get path
      assert_response :success, "#{key} doesn't open #{path}"
    end
  end

  test "ver antes de abrirlos lifts both locks only for that person" do
    CompanyReveal.close!
    assert @counselor.company_hidden?
    @counselor.update!(access_grants: %w[abierto])
    user = User.find(@counselor.id)
    refute user.company_hidden?
    refute user.jovenes_hidden?
  end

  test "lent accounts never reach direction, the logística directors, or whoever has lent accesses" do
    @counselor.update!(access_grants: %w[cuentas])
    sign_in_as(@counselor)
    plain = staff_account(:consejero, name: "Luis")
    lent = staff_account(:consejero, name: "Eva").tap { |user| user.update!(access_grants: %w[agenda]) }

    [ staff_account(:director, name: "Olga"), staff_account(:director_logistica, name: "Rita"), lent ].each do |user|
      assert_no_changes -> { user.reload.password_digest } do
        patch participant_account_path(user.participant)
      end
    end
    assert_changes -> { plain.reload.password_digest } do
      patch participant_account_path(plain.participant)
    end
  end

  test "on the phone, a counselor finds in Más what was lent" do
    @counselor.update!(access_grants: %w[inventario historial])
    sign_in_as(@counselor)
    get dashboard_path
    assert_select "dialog a[href='#{inventories_path}']"
    assert_select "dialog a[href='#{audit_logs_path}']"
  end

  test "moving someone to the reserve takes every lent access away" do
    @counselor.update!(access_grants: %w[agenda total])
    participants(:maria).reserve!
    assert_empty @counselor.reload.access_grants
  end
end
