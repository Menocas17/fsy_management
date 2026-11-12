require "test_helper"

# Pequeños cierres: respuestas que antes eran un error 500 o un registro silencioso.
class HardeningTest < ActionDispatch::IntegrationTest
  setup do
    @admin = User.create!(email_address: "raiz@fsy.com", password: "Administrador1!", superadmin: true)
  end

  test "an assignment status that doesn't exist is refused instead of raising" do
    sign_in_as(@admin)
    assignment = participants(:maria).assignments.create!(title: "Devocional", assigned_by_name: "Sistema")

    patch assignment_path(assignment), params: { assignment: { status: "inventado" } }

    assert_response :redirect
    assert_equal "No se pudo cambiar el estado de la asignación.", flash[:alert]
    assert assignment.reload.status_pendiente?
  end

  test "the auxiliar company only takes one of the auxiliares it offers" do
    sign_in_as(@admin)
    branch = AuxiliarCompany.create!(name: "Auxiliar Alfa")

    assert_no_difference -> { Membership.count } do
      post assign_staff_auxiliar_company_path(branch), params: { participant_id: participants(:juan).id }
    end
    assert_equal "Esa persona no se puede asignar a esta compañía auxiliar.", flash[:alert]
  end

  test "sign in is limited per account, not for everyone behind the same network" do
    user = User.create!(email_address: "persona@fsy.com", password: "Contrasena1!", participant: participants(:maria))
    with_memory_cache do
      10.times { post session_path, params: { email_address: "persona@fsy.com", password: "mala" } }
      post session_path, params: { email_address: "persona@fsy.com", password: "Contrasena1!" }
      assert_equal "Intenta de nuevo más tarde", flash[:alert]

      post session_path, params: { email_address: @admin.email_address, password: "Administrador1!" }
      assert_redirected_to dashboard_path
    end
    assert user.sessions.none?
  end

  test "an inventory whose medicines are in clinical notes can't be deleted" do
    inventory = Inventory.create!(name: "Botiquín", infirmary: true)
    item = inventory.items.create!(name: "Acetaminofén", unit: "tabletas")
    item.adjust!(delta: 10, participant: nil, reason: :inicial)
    visit = InfirmaryVisit.admit_directly(participants(:juan), by: nil, reason: "fiebre")
    assert visit.start
    note = visit.notes.build(medication: true, author_name: "Enfermería")
    note.doses_to_give = [ { item_id: item.id, quantity: "2" } ]
    assert note.save_with_doses(by: nil)

    sign_in_as(@admin)
    assert_no_difference -> { Inventory.count } do
      delete inventory_path(inventory)
    end
    assert_match(/fichas de enfermería/, flash[:alert])
    assert_equal [ "Acetaminofén × 2 tabletas" ], note.reload.dose_labels
  end

  test "alerts the app sends on its own don't add a second line to Historial" do
    assert_no_difference -> { AuditLog.count } do
      Alert.create!(title: "Gasto aprobado", body: "…", audience: :individual, recipient: participants(:maria),
                    source: :finanzas, sender_name: "Finanzas")
    end
    assert_difference -> { AuditLog.alertas.count }, 1 do
      Alert.create!(title: "Reunión", body: "A las 7", audience: :todos, sender_name: "Dirección")
    end
  end

  test "alert images must be photos" do
    alert = Alert.new(title: "Aviso", body: "…", audience: :todos, sender_name: "Dirección")
    alert.images.attach(io: StringIO.new("<svg/>"), filename: "x.svg", content_type: "image/svg+xml")

    assert_not alert.valid?
    assert_match(/deben ser fotos/, alert.errors.full_messages.to_sentence)
  end

  private
    # En las pruebas la caché no guarda nada (null_store) y rate_limit se quedó con ella al cargar la clase: se
    # le presta un contador de verdad mientras dura el bloque.
    def with_memory_cache
      counts = Hash.new(0)
      store = SessionsController.cache_store
      store.define_singleton_method(:increment) { |key, amount = 1, **| counts[key] += amount }
      yield
    ensure
      store.singleton_class.send(:remove_method, :increment)
    end
end
