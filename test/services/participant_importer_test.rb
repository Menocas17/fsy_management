require "test_helper"

class ParticipantImporterTest < ActiveSupport::TestCase
  FIXTURE = Rails.root.join("test/fixtures/files/participantes.xlsx").to_s

  setup { @company = Company.create!(number: 3) }

  test "clean rows go straight in; rows with a problem wait outside the base" do
    import = nil
    assert_difference -> { Participant.count }, 2 do
      import = ParticipantImporter.new(FIXTURE).call.import
    end

    assert_equal 2, import.count_of(:imported)
    assert_equal [ "Sofía", "Pedro" ], import.rows.pending.map { |row| row.values["first_name"] }
    assert_nil Participant.find_by(first_name: "Sofía"), "a row in wait is not in the base"
    assert_equal 4, import.rows.count, "the empty row is not stored"
  end

  test "maps the Spanish headers onto enums, company and the jsonb fields" do
    ParticipantImporter.new(FIXTURE).call
    ana = Participant.find_by(first_name: "Ana", last_name: "Ruiz")

    assert_equal [ 15, "M", "las_americas", "las_mercedes", "s", "joven", "101" ],
                 [ ana.age, ana.gender, ana.stake, ana.ward, ana.shirt_number, ana.rol, ana.room ]
    assert_equal @company, ana.company
    assert_equal "8888-1111", ana.phone_number
    assert_equal "Alergias: Maní", ana.medical_information
  end

  test "a row in wait says why, and which issues block approving it" do
    import = ParticipantImporter.new(FIXTURE).call.import
    sofia, pedro = import.rows.pending.to_a

    assert_equal [ "La compañía 99 no existe: quedaría sin compañía" ], sofia.issues.map { |i| i["text"] }
    refute sofia.blocking?, "a missing company can be approved knowingly"
    assert pedro.blocking?
    assert_match(/Fecha de nacimiento/, pedro.issues.first["text"])
  end

  test "running it twice holds every row as a duplicate, pointing at the existing ficha" do
    ParticipantImporter.new(FIXTURE).call

    assert_no_difference -> { Participant.count } do
      second = ParticipantImporter.new(FIXTURE).call.import
      ana = second.rows.find { |row| row.values["first_name"] == "Ana" }
      assert ana.pending?
      assert_equal Participant.find_by(first_name: "Ana").id, ana.issues.first["match_id"]
    end
  end

  test "an unreadable file comes back as a message, not an exception" do
    importer = ParticipantImporter.new(Rails.root.join("README.md").to_s).call

    assert importer.fatal.present?
    assert_nil importer.import
  end

  test "a Nicaraguan cédula is kept whole, and the same cédula written differently is the same person" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol,Cédula",
                          "Luis,Mena,30,H,Villa Flor,L,Logística,001-010190-0001A",
                          "Otro,Nombre,31,H,Villa Flor,M,Logística,0010101900001a" ]

    luis = Participant.find_by(first_name: "Luis")
    assert_equal [ "0010101900001A", "001-010190-0001A" ], [ luis.identity_document, luis.formatted_identity_document ]
    assert_equal [ [ "Duplicado: esta persona ya existe", luis.id ] ], import.rows.pending.flat_map { |r| r.issues.map { |i| [ i["text"], i["match_id"] ] } }
  end

  test "two people with the same name are not merged unless age and stake match too" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla",
                          "María,López,15,M,Villa Flor,S",
                          "María,López,17,M,Las Américas,M",
                          "María,López,15,M,Villa Flor,S" ]

    texts = import.rows.pending.map { |row| row.issues.map { |i| i["text"] } }
    assert_equal [ [ "Mismo nombre que otra persona" ], [ "Duplicado: esta persona ya existe" ] ], texts
  end

  test "same email or phone as someone else waits for approval" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Correo,Teléfono",
                          "Ana,Uno,15,M,Villa Flor,S,familia@correo.com,8888-1111",
                          "Beto,Dos,16,H,Villa Flor,M,FAMILIA@correo.com,+505 8888 1111" ]

    beto = import.rows.pending.sole
    assert_equal [ "Mismo correo que otra persona", "Mismo teléfono que otra persona" ], beto.issues.map { |i| i["text"] }
    refute beto.blocking?
  end

  test "the leadership is one man and one woman per role: a third one waits, blocked" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol",
                          "Pedro,Director,55,H,Villa Flor,L,Director",
                          "Rosa,Directora,53,M,Villa Flor,M,Directora",
                          "Luis,Coord,45,H,Villa Flor,L,Coordinador",
                          "Ana,Coord,44,M,Villa Flor,M,Coordinadora",
                          "Beto,Coord,46,H,Villa Flor,L,Coordinador",
                          "Juan,Logística,42,H,Villa Flor,L,Director de logística" ]

    assert_equal [ 2, 2, 1 ], [ Participant.director.count, Participant.coordinador.count, Participant.director_logistica.count ]
    beto = import.rows.pending.sole
    assert beto.blocking?
    assert_match(/Ya hay coordinador hombre: Luis Coord/, beto.issues.first["text"])
    assert_equal Participant.find_by(first_name: "Luis").id, beto.issues.first["match_id"]
  end

  test "counselors are staffed one man and one woman per company; the rest wait" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol,Compañía",
                          "Luis,Uno,25,H,Villa Flor,M,Consejero,3",
                          "Ana,Dos,24,M,Villa Flor,S,Consejera,3",
                          "Beto,Tres,26,H,Villa Flor,L,Consejero,3",
                          "Sara,Cuatro,23,M,Villa Flor,S,Consejero,",
                          "Juan,Cinco,27,H,Villa Flor,M,Consejero,99" ]

    assert_equal %w[Luis Ana], @company.memberships.includes(:participant).map { |m| m.participant.first_name }
    issues = import.rows.pending.to_h { |row| [ row.values["first_name"], row.issues.first ] }
    assert_equal "Compañía 3 ya tiene consejero: Luis Uno", issues["Beto"]["text"]
    assert issues["Beto"]["blocking"]
    refute issues["Sara"]["blocking"], "without company it can be approved and staffed later"
    assert issues["Juan"]["blocking"]
  end

  test "auxiliaries are staffed on their auxiliary company by name, or through their company" do
    beta = AuxiliarCompany.create!(name: "Auxiliar Beta")
    @company.update!(auxiliar_company: beta)
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol,Compañía auxiliar,Compañía",
                          "Luis,Uno,30,H,Villa Flor,M,Auxiliar,beta,",
                          "Ana,Dos,31,M,Villa Flor,S,Auxiliar,,3",
                          "Beto,Tres,32,H,Villa Flor,L,Auxiliar,Auxiliar Beta,",
                          "Sara,Cuatro,33,M,Villa Flor,S,Auxiliar,Zeta," ]

    assert_equal %w[Ana Luis], beta.auxiliars.map(&:first_name).sort
    texts = import.rows.pending.map { |row| row.issues.first["text"] }
    assert_equal [ "Auxiliar Beta ya tiene coordinador auxiliar hombre: Luis Uno", "La compañía auxiliar «Zeta» no existe" ], texts
  end

  test "logística lands in its area by name; an area that doesn't exist or doesn't fit the role waits" do
    finanzas = LogisticsArea.create!(name: "Finanzas", finance: true)
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol,Área",
                          "Luis,Uno,30,H,Villa Flor,M,Logística,finanzas",
                          "Ana,Dos,31,M,Villa Flor,S,Logística,Bodega",
                          "Beto,Tres,32,H,Villa Flor,L,Consejero,Finanzas" ]

    assert_equal finanzas, Participant.find_by(first_name: "Luis").logistics_area
    texts = import.rows.pending.map { |row| row.issues.map { _1["text"] } }.flatten
    assert_includes texts, "El área «Bodega» no existe: quedaría sin área (créala en Áreas)"
    assert_includes texts, "El área no aplica a su rol: se ignora"
    refute import.rows.pending.any?(&:blocking?)
  end

  test "roles by their Spanish name and in feminine; an unknown one waits as joven" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla,Rol,Compañía",
                          "Ana,Uno,40,M,Villa Flor,M,Directora de logística,",
                          "Eva,Tres,25,M,Villa Flor,S,consejera,3",
                          "Juan,Cuatro,30,H,Villa Flor,M,Voluntario," ]

    assert_equal %w[director_logistica consejero], %w[Ana Eva].map { |name| Participant.find_by(first_name: name).rol }
    assert import.rows.pending.any? { |row| row.values["first_name"] == "Juan" && row.issues.first["text"].include?("«Voluntario» no existe") }
  end

  test "F means mujer, and an age in words blocks as not a number" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Estaca,Talla",
                          "Sara,Uno,15,F,Villa Flor,S",
                          "Luis,Dos,quince,H,Villa Flor,M" ]

    assert_equal "M", Participant.find_by(first_name: "Sara").gender
    assert_equal [ "Edad debe ser un número" ], import.rows.pending.sole.issues.map { |i| i["text"] }
  end


  test "the official church file goes in as it is downloaded, empty first row included" do
    import = ParticipantImporter.new(Rails.root.join("test/fixtures/files/formato_iglesia.xlsx").to_s).call.import
    sofia = Participant.find_by!(last_name: "Martínez")

    assert_equal [ "Sofía Isabel", "Sofi", Date.new(2010, 3, 14), 16, "M", "m" ],
                 [ sofia.first_name, sofia.preferred_name, sofia.birth_date, sofia.age, sofia.gender, sofia.shirt_number ]
    assert_equal [ "bello_horizonte", "la_rotonda" ], [ sofia.stake, sofia.ward ], "«Estaca Managua Nicaragua Bello Horizonte» is Bello Horizonte"
    assert_equal [ "Asma leve, usa inhalador", "No come mariscos", "Ansiedad en lugares con mucha gente" ],
                 [ sofia.medical_information, sofia.diet, sofia.emotional_information ]
    assert_equal [ "María Martínez", "8765 4321", "maria@example.com", "Roberto Martínez", "8890 1122", "roberto@example.com" ],
                 [ sofia.emergency_contact_name, sofia.emergency_contact_number, sofia.emergency_contact_email,
                   sofia.emergency_contact_2_name, sofia.emergency_contact_2_number, sofia.emergency_contact_2_email ]
    assert_equal [ "Carlos Mendoza", "obispo@example.com" ], [ sofia.bishop_name, sofia.bishop_email ]
    assert_equal 3, import.rows.first.row_number, "the row numbers are the spreadsheet's"
    ana = Participant.find_by!(last_name: "Kingsman")
    assert_equal [ "puerto_cabezas", "loma_verde_puerto_cabezas", "Rama Loma Verde" ], [ ana.stake, ana.ward, ana.ward_name ],
                 "the ward is looked up inside its own stake"

    luis = import.rows.pending.sole
    assert_equal "Luis", luis.values["first_name"]
    assert luis.blocking?, "a joven from a stake that doesn't take part waits"
    assert_match "Estaca León Nicaragua", luis.issues.first["text"]
  end

  test "the counselors' upload makes every row a counselor, who may come from another stake" do
    import = ParticipantImporter.new(Rails.root.join("test/fixtures/files/formato_iglesia.xlsx").to_s, role: "consejero").call.import
    assert_empty import.rows.pending, "the Church's file has no company column: counselors enter and get one later"

    luis = Participant.find_by!(first_name: "Luis")

    assert luis.consejero?
    assert_equal [ nil, "Estaca León Nicaragua", "Barrio Sutiava", Date.new(2009, 8, 5) ],
                 [ luis.stake, luis.other_stake, luis.other_ward, luis.birth_date ]
  end

  test "a joven from a ward that doesn't take part waits" do
    import = import_csv [ "Nombres,Apellidos,Cumpleaños,Sexo,Estaca,Barrio,Talla",
                          "Rosa,Uno,14/03/2010,Femenino,Villa Flor,Altamira,S" ]

    assert_equal [ "El barrio «Altamira» no es de la Estaca Villa Flor" ], import.rows.pending.sole.issues.map { |i| i["text"] }
  end
  test "the Church's file: «Nombre de pila», sizes in English, «Participante», the US inscription date and its status" do
    import = import_csv [ "Nombre de pila,Apellido,Cumpleaños,Sexo,Talla de camiseta,Nombre de la estaca o distrito,Fecha,Estado,Tipo",
                          "Jhon,Smith,2009-01-03,Hombre,X-Large,Managua Nicaragua Bello Horizonte Stake,\"7/2/2026, 12:43:05 PM\",Aprobado,Participante" ]

    assert_equal 1, import.count_of(:imported)
    jhon = Participant.find_by(first_name: "Jhon")
    assert_equal [ "xl", "joven", Date.new(2026, 7, 2), "Aprobado" ],
                 [ jhon.shirt_number, jhon.rol, jhon.date_of_inscription, jhon.registration_status ]
  end

  test "«Rol» wins over the Church's «Tipo» when a file brings both" do
    import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca,Tipo,Rol", "Lía,Rocha,30,Mujer,M,Bello Horizonte,Participante,Logística" ]

    assert_equal "logistica", Participant.find_by(first_name: "Lía").rol
  end

  test "«todo bien» in the medical, diet or emotional information comes in blank; real notes stay" do
    import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca,Información médica,Información alimentaria,Información emocional",
                 "Ana,Ruiz,15,Mujer,S,Bello Horizonte,Todo bien,Como de todo,Asma leve" ]

    ana = Participant.find_by(first_name: "Ana")
    assert_equal [ nil, nil, "Asma leve" ], [ ana.medical_information, ana.diet, ana.emotional_information ]
  end

  test "a counselor waits for want of a company only when the file has a company column" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca,Compañía", "Eva,Paz,25,Mujer,M,Villa Flor," ], role: "consejero"
    assert_equal [ "Consejero sin compañía: se puede aprobar y asignarlo después" ], import.rows.pending.sole.issues.map { |i| i["text"] }

    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca", "Ivy,Paz,25,Mujer,M,Villa Flor" ], role: "consejero"
    assert_equal 1, import.count_of(:imported)
  end

  test "a cancelled inscription waits for someone to decide" do
    import = import_csv [ "Nombre de pila,Apellido,Edad,Sexo,Talla de camiseta,Nombre de la estaca o distrito,Estado", "Keysha,Lacayo,20,Mujer,X-Small,Puerto Cabezas Nicaragua District,Cancelado" ], role: "consejero"

    assert_equal [ "Su inscripción está cancelada: revisa si de verdad viene antes de aprobarla" ], import.rows.pending.sole.issues.map { |i| i["text"] }
    refute import.rows.sole.blocking?
  end

  test "a counselor's emotional information comes in only when there is something to attend" do
    import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca,Información emocional,Información médica,Información alimentaria",
                 "Uno,Paz,25,Hombre,M,Villa Flor,Alegre premium 4K,None.,De todo se come", "Dos,Paz,25,Hombre,M,Villa Flor,Soltero,.,Whatever",
                 "Tres,Paz,25,Hombre,M,Villa Flor,Ansiedad leve,Asma,No como mariscos", "Cuatro,Paz,25,Hombre,M,Villa Flor,timida,-,-" ], role: "consejero"

    notes = %w[Uno Dos Tres Cuatro].map { |name| Participant.find_by!(first_name: name).then { [ _1.emotional_information, _1.medical_information, _1.diet ] } }
    assert_equal [ [ nil, nil, nil ], [ nil, nil, nil ], [ "Ansiedad leve", "Asma", "No como mariscos" ], [ "timida", nil, nil ] ], notes
  end

  test "a joven's emotional information keeps whatever isn't just «todo bien»" do
    import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla,Estaca,Información emocional", "Ana,Ruiz,15,Mujer,S,Bello Horizonte,Me cuesta hacer amigos",
                 "Bea,Ruiz,15,Mujer,S,Bello Horizonte,Feliz" ]

    assert_equal [ "Me cuesta hacer amigos", nil ], %w[Ana Bea].map { Participant.find_by!(first_name: _1).emotional_information }
  end

  test "a size out of the list says which, and blocks" do
    import = import_csv [ "Nombres,Apellidos,Edad,Sexo,Talla", "Ana,Ruiz,15,Mujer,XX-Large" ]

    assert_includes import.rows.first.issues.map { |issue| issue["text"] }, "La talla «XX-Large» no existe (XS a XL)"
  end

  private
    def import_csv(lines, role: nil)
      Tempfile.create([ "carga", ".csv" ]) do |file|
        file.write(lines.join("\n"))
        file.flush
        ParticipantImporter.new(file.path, role: role).call.import
      end
    end
end
