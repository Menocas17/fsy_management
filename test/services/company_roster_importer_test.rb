require "test_helper"

class CompanyRosterImporterTest < ActiveSupport::TestCase
  HEADER = "Nombre de pila,Apellido,Cumpleaños,Sexo,Teléfono,Talla de camiseta,Tipo,Nombre de la estaca o distrito,Nombre del barrio o rama,Compañia Real "

  setup do
    @company_one = Company.create!(number: 1)
    @company_two = Company.create!(number: 2)
  end

  test "recognizes the church file with its company column as a roster, and a companies-only file as not" do
    with_csv([ HEADER, "Ana,Ruiz,2010-07-02,Mujer,88881111,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1" ]) do |path|
      assert CompanyRosterImporter.roster?(path)
    end
    with_csv([ "Número,Compañía auxiliar,Comedor", "1,Alfa,Salón Nicaragua" ]) do |path|
      assert_not CompanyRosterImporter.roster?(path)
    end
  end

  test "new jóvenes enter already in their company, and missing companies are created" do
    importer = import([ HEADER,
                        "Ana,Ruiz,2010-07-02,Mujer,88881111,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1",
                        "Luis,Mena,2011-03-04,Hombre,88882222,Medium,Participante,Puerto Cabezas Nicaragua District,Bilwi Branch,7" ])

    assert_equal [ 2, 0, 0, 1 ], [ importer.summary.created, importer.summary.moved, importer.summary.pending, importer.summary.companies ]
    ana = Participant.find_by!(first_name: "Ana")
    assert_equal [ @company_one, "joven", "villa_flor", "rene_polanco" ], [ ana.company, ana.rol, ana.stake, ana.ward ]
    assert_equal "Compañía 7", Participant.find_by!(first_name: "Luis").company.name
  end

  test "who is already in the system only gets their company, even written differently or with names swapped" do
    juana = joven("Juana Isabel", "López Fonseca", Date.new(2009, 4, 6), company: @company_one, phone: "57331032")
    carlos = joven("Carlos", "Pérez", Date.new(2012, 1, 1))

    importer = assert_no_difference(-> { Participant.count }) do
      import([ HEADER,
               "Lopez Fonseca,Juana isabel,2009-04-06,Mujer,5733 1032,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2",
               "CARLOS,perez,2012-01-01,Hombre,,Medium,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])
    end

    assert_equal [ @company_two, @company_two ], [ juana.reload.company, carlos.reload.company ]
    assert_equal [ 0, 2, 0 ], [ importer.summary.created, importer.summary.moved, importer.summary.pending ]
    rows = importer.import.rows.to_a
    assert rows.all?(&:assigned?)
    assert_match "Pasó de la Compañía 1 a la Compañía 2", rows.first.issues.first["text"]
    assert_equal "57331032", juana.phone_number, "the rest of the ficha is not touched"
  end

  test "who is in the reserve stays pending instead of entering twice" do
    joven("Juana Isabel", "López Fonseca", Date.new(2009, 4, 6)).reserve!

    importer = assert_no_difference(-> { Participant.unscoped.count }) do
      import([ HEADER, "Lopez Fonseca,Juana isabel,2009-04-06,Mujer,5733 1032,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])
    end
    assert_equal ImportRowEvaluator::IN_RESERVE, importer.import.rows.sole.issues.first["text"]
  end

  test "someone already in their company is left as is" do
    juana = joven("Juana", "López", Date.new(2009, 4, 6), company: @company_one)

    importer = import([ HEADER, "Juana,López,2009-04-06,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1" ])

    assert_equal [ 1, 0 ], [ importer.summary.unchanged, importer.summary.moved ]
    assert_equal @company_one, juana.reload.company
  end

  test "a missing middle name still finds them by birth date and a shared phone or name" do
    ana = joven("Ana Victoria", "Ruiz Silva", Date.new(2010, 7, 2), phone: "85651630")

    import([ HEADER, "Ana,Ruiz Silva,2010-07-02,Mujer,8565 1630,Small,Participante,Managua Nicaragua Las Américas Stake,Ciudadela Ward,2" ])

    assert_equal @company_two, ana.reload.company
  end

  test "twins (same birth date, surname, phone and email, even a shared first name) are not mistaken for each other" do
    david = joven("Julio David", "Castro Jara", Date.new(2013, 4, 3), phone: "84123277", company: @company_one)

    importer = import([ HEADER, "Julio César,Castro Jara,2013-04-03,Hombre,+505 8412 3277,Small,Participante,Managua Nicaragua Las Américas Stake,Ciudadela Ward,2" ])

    assert_equal 1, importer.summary.created, "sharing their parents' phone does not stop a new joven here"
    assert_equal @company_two, Participant.find_by!(first_name: "Julio César").company
    assert_equal @company_one, david.reload.company
  end

  test "a joven with the same name and another birth date waits: it could be a typo" do
    joven("Ana", "Ruiz", Date.new(2010, 7, 2), company: @company_one)

    importer = import([ HEADER, "Ana,Ruiz,2010-07-03,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])

    row = importer.import.rows.sole
    assert row.pending?
    assert_match "Mismo nombre", row.issues.first["text"]
  end

  test "a birth date with an impossible year is reported as unreadable" do
    importer = import([ HEADER, "Marcela,Velásquez,0008-11-26,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])

    assert_match "no se entiende", importer.import.rows.sole.issues.first["text"]
  end

  test "a staff ficha with the same name and birth date waits: it is not a joven" do
    maria = participants(:maria)
    maria.update!(birth_date: Date.new(2001, 1, 1))

    importer = import([ HEADER, "María,García,2001-01-01,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])

    row = importer.import.rows.sole
    assert row.pending?
    assert_match "como consejero", row.issues.first["text"]
    assert_equal maria.id, row.issues.first["match_id"]
  end

  test "two fichas that could be the same person wait with both to choose from" do
    first = joven("Ana", "Ruiz", Date.new(2010, 7, 2))
    second = joven("Ana", "Ruiz", Date.new(2010, 7, 2))

    importer = import([ HEADER, "Ana,Ruiz,2010-07-02,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])

    row = importer.import.rows.sole
    assert row.pending?
    assert_equal [ first.id, second.id ].sort, row.issues.filter_map { _1["match_id"] }.sort
  end

  test "someone twice in the file with different companies waits on both rows; with the same company, the second is spare" do
    importer = import([ HEADER,
                        "Carlos,Silva,2013-12-10,Hombre,,Medium,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1",
                        "Carlos ,Silva,2013-12-10,Hombre,,Medium,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2",
                        "Mia,Romero,2012-01-07,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2",
                        "Mia,Romero,2012-01-07,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,2" ])

    rows = importer.import.rows.index_by(&:row_number)
    assert rows[2].pending? && rows[3].pending?
    assert_match "compañías distintas: también en la fila 3 (Compañía 2)", rows[2].issues.first["text"]
    assert_nil Participant.find_by(first_name: "Carlos", last_name: "Silva")
    assert rows[4].imported?
    assert rows[5].pending?
    assert_match "Repetida: ya viene en la fila 4", rows[5].issues.first["text"]
  end

  test "a new joven with a problem waits like in the jóvenes import" do
    importer = import([ HEADER, "Eva,Paz,2010-01-01,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Barrio Inventado,1" ])

    assert importer.import.rows.sole.pending?
    assert_nil Participant.find_by(first_name: "Eva")
  end

  test "counts the jóvenes of the system that are not in the file" do
    joven("Otro", "Joven", Date.new(2011, 1, 1))

    importer = import([ HEADER, "Ana,Ruiz,2010-07-02,Mujer,,Small,Participante,Managua Nicaragua Villa Flor Stake,Rene Polanco Ward,1" ])

    assert_equal 2, importer.summary.unlisted, "Otro Joven and the fixture's Juan"
  end

  test "without a company column it says so" do
    importer = import([ "Nombre de pila,Apellido,Cumpleaños", "Ana,Ruiz,2010-07-02" ])

    assert_match "columna de la compañía", importer.fatal
  end

  test "a pending row can be assigned to the ficha it matches" do
    juana = joven("Juana", "López", Date.new(2009, 4, 6), company: @company_one)
    row = ParticipantImport.create!(filename: "x.xlsx", uploaded_by_name: "Admin").rows.create!(
      row_number: 2, status: :pending, values: { "first_name" => "Juana", "company_number" => "2" },
      issues: [ { "text" => "Repetida", "blocking" => true, "match_id" => juana.id } ])

    assert row.assign_to!(juana, "Admin")
    assert row.reload.assigned?
    assert_equal [ juana, @company_two ], [ row.participant, juana.reload.company ]
    assert_not row.assign_to!(participants(:maria), "Admin")
  end

  private
    def joven(first, last, birth_date, company: nil, phone: nil)
      Participant.create!(first_name: first, last_name: last, birth_date: birth_date, gender: "M", rol: "joven",
                          stake: "villa_flor", ward: "rene_polanco", shirt_number: "s", company: company, phone_number: phone)
    end

    def import(lines)
      with_csv(lines) { |path| CompanyRosterImporter.new(path).call }
    end

    def with_csv(lines)
      Tempfile.create([ "companias", ".csv" ]) do |file|
        file.write(lines.join("\n"))
        file.flush
        yield file.path
      end
    end
end
