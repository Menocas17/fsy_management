require "test_helper"

class CompanyRosterImportsTest < ActionDispatch::IntegrationTest
  HEADER = "Nombre de pila,Apellido,Cumpleaños,Sexo,Talla de camiseta,Tipo,Nombre de la estaca o distrito,Nombre del barrio o rama,Compañia Real"

  setup do
    sign_in_as(users(:one))
    @company = Company.create!(number: 1)
  end

  test "the church file with companies goes to a saved report: who entered, who was already there, who waits" do
    ana = Participant.create!(first_name: "Ana", last_name: "Ruiz", birth_date: Date.new(2010, 7, 2), gender: "M", rol: "joven",
                              stake: "villa_flor", ward: "rene_polanco", shirt_number: "s")

    assert_difference -> { Participant.count }, 1 do
      post company_imports_path, params: { file: csv_upload([ HEADER,
        "Ruiz,Ana,2010-07-02,Mujer,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1",
        "Luis,Mena,2011-03-04,Hombre,Medium,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,3",
        "Eva,Paz,2010-01-01,Mujer,Small,Participante,Managua Nicaragua Villa Flor Stake,Barrio Inventado,1" ]) }
    end
    import = ParticipantImport.last
    assert_redirected_to participant_import_path(import)
    assert_equal @company, ana.reload.company
    assert_equal "Compañía 3", Participant.find_by!(first_name: "Luis").company.name
    assert_equal "companias", AuditLog.last.category

    follow_redirect!
    assert_select "[data-import-count='entraron']", text: "1"
    assert_select "[data-import-count='ya-estaban']", text: "1"
    assert_select "[data-import-count='por-resolver']", text: "1"

    get participant_import_path(import, vista: "ya-estaban")
    assert_select "[data-rows='ya-estaban']", text: /Ana Ruiz.*Compañía 1/m
  end

  test "a pending row that is someone already in the system is assigned from the report with «Es esta persona»" do
    juan = participants(:juan)
    post company_imports_path, params: { file: csv_upload([ HEADER,
      "Juan,Pérez,,Hombre,Medium,Participante,Managua Nicaragua Bello Horizonte Stake,La Rotonda Ward,1",
      "Juan,Pérez,,Hombre,Medium,Participante,Managua Nicaragua Bello Horizonte Stake,La Rotonda Ward,2" ]) }
    import = ParticipantImport.last
    row = import.rows.pending.find_by!(row_number: 2)

    get participant_import_path(import)
    assert_select "[data-pending-row='2'] [data-assign-match='#{juan.id}']"

    patch assign_participant_import_row_path(import, row), params: { match_id: juan.id }

    assert_redirected_to participant_import_path(import, anchor: "fila-2")
    assert_equal @company, juan.reload.company
    assert row.reload.assigned?
  end

  test "it only assigns to a ficha the row matches" do
    post company_imports_path, params: { file: csv_upload([ HEADER,
      "Zoe,Lara,2010-01-01,Mujer,Small,Participante,Managua Nicaragua Villa Flor Stake,Barrio Inventado,1" ]) }
    import = ParticipantImport.last

    patch assign_participant_import_row_path(import, import.rows.sole), params: { match_id: participants(:juan).id }

    assert_nil participants(:juan).reload.company
    assert import.rows.sole.reload.pending?
  end

  private
    def csv_upload(lines)
      file = Tempfile.new([ "companias", ".csv" ])
      file.write(lines.join("\n"))
      file.rewind
      Rack::Test::UploadedFile.new(file.path, "text/csv", original_filename: "companias.csv")
    end
end
