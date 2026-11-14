require "test_helper"
require "caxlsx"

class EmailConfirmationsTest < ActiveSupport::TestCase
  setup do
    @dir = Dir.mktmpdir
    Participant.update_all(contact_info: {})
  end

  teardown { FileUtils.remove_entry(@dir) }

  def counselor(first_name, last_name, phone:, email: nil)
    Participant.create!(first_name: first_name, last_name: last_name, age: 25, stake: "villa_flor", shirt_number: "m",
                        gender: "H", rol: :consejero, phone_number: phone, email_address: email)
  end

  # Como lo baja Google Forms: marca temporal, nombre completo, correo y teléfono (a veces número, a veces texto).
  def sheet(*rows)
    path = File.join(@dir, "respuestas.xlsx")
    package = Axlsx::Package.new
    package.workbook.add_worksheet do |ws|
      ws.add_row [ "Marca temporal", "Nombre completo", "Correo electronico actual en uso", "Telefono" ]
      rows.each { |row| ws.add_row [ Time.current, *row ] }
    end
    package.serialize(path)
    path
  end

  test "matches counselors by phone and name, and only changes what needs changing" do
    javier = counselor("Javier Antonio", "Zapata Solano", phone: "8660-4728", email: "viejo@gmail.com")
    david = counselor("David Ezequiel", "Calero Pérez", phone: "5803 4886", email: "calerod582@gmail.com")
    haslin = counselor("Haslin Michel", "Reyes Winchan", phone: "+505 7522 9127")
    otro = counselor("Otro", "Consejero", phone: "88887777", email: "otro@gmail.com")

    confirmations = EmailConfirmations.new(sheet(
      [ "Javier Antonio Zapata Solano", " JavierZapata@Gmail.com ", 86604728.0 ],
      [ "David ezequiel calero", "calerod582@gmail.com", 58034886.0 ],
      [ "Haslin Michel Reyes Winchan ", "haslinreyes6@gmail.com", "7522 9127 " ],
      [ "Alguien Distinto", "alguien@gmail.com", "8888 7777" ],
      [ "Nadie Conocido", "nadie@gmail.com", "11112222" ]
    ))
    statuses = confirmations.results.to_h { |result| [ result.row.name.strip, result.status ] }

    assert_equal({ "Javier Antonio Zapata Solano" => :update, "David ezequiel calero" => :same,
                   "Haslin Michel Reyes Winchan" => :update, "Alguien Distinto" => :name_mismatch,
                   "Nadie Conocido" => :not_found }, statuses)

    assert_difference -> { AuditLog.where(category: "participantes").count }, 2 do
      assert_equal 2, confirmations.run
    end
    assert_equal "javierzapata@gmail.com", javier.reload.email_address
    assert_equal "haslinreyes6@gmail.com", haslin.reload.email_address
    assert_equal "otro@gmail.com", otro.reload.email_address
    assert_equal "calerod582@gmail.com", david.reload.email_address
  end

  test "whoever already signed in is skipped; with an account not used yet, only the ficha changes" do
    used = counselor("Ana María", "López Ruiz", phone: "81111111", email: "ana@gmail.com")
    User.create!(email_address: "ana@gmail.com", password: "Consejera1!", participant: used, first_signed_in_at: 1.day.ago)
    unused = counselor("Beto José", "Pérez Mora", phone: "82222222", email: "beto@gmail.com")
    account = User.create!(email_address: "beto@gmail.com", password: "Consejero1!", participant: unused)

    confirmations = EmailConfirmations.new(sheet(
      [ "Ana María López Ruiz", "ana.nueva@gmail.com", "81111111" ],
      [ "Beto Pérez", "beto.nuevo@gmail.com", "82222222" ]
    ))

    assert_equal %i[signed_in account_pending], confirmations.results.map(&:status)
    confirmations.run
    assert_equal "ana@gmail.com", used.reload.email_address
    assert_equal "beto.nuevo@gmail.com", unused.reload.email_address
    assert_equal "beto@gmail.com", account.reload.email_address, "el correo de la cuenta no cambia solo"
  end

  test "bad emails, a phone that matches nobody, repeated answers and an email already in use" do
    carla = counselor("Carla Sofía", "Mena Ruiz", phone: "83333333")
    dani = counselor("Daniel", "Solís Paz", phone: "84444444")
    counselor("Eva", "Ríos Gil", phone: "85555555", email: "eva@gmail.com")
    fabi = counselor("Fabiola", "Torres Luna", phone: "86666666")

    confirmations = EmailConfirmations.new(sheet(
      [ "Carla Sofia Mena Ruiz", "carla@gmail.com", "83333333" ],
      [ "Carla Sofía Mena Ruiz", "carla.ultima@gmail.com", "83333333" ],
      [ "Daniel Solís Paz", "daniel@gmail.comrbanizacion", "84444444" ],
      [ "Eva Ríos", "evapersonal", "85555555" ],
      [ "Fabiola Torres Luna", "eva@gmail.com", "86666666" ],
      [ "Carla Mena", "otro@gomail.com", "" ]
    ))
    by_name = confirmations.results.to_h { |result| [ result.row.name, [ result.status, result.participant ] ] }

    assert_equal 5, confirmations.results.size, "de Carla cuenta la última respuesta con su teléfono"
    assert_equal [ :update, carla ], by_name["Carla Sofía Mena Ruiz"]
    assert_equal "carla.ultima@gmail.com", confirmations.results.find { _1.participant == carla && _1.status == :update }.row.email
    assert_equal [ :suspicious, dani ], by_name["Daniel Solís Paz"]
    assert_equal :invalid, by_name["Eva Ríos"].first
    assert_equal [ :taken, fabi ], by_name["Fabiola Torres Luna"]
    assert_equal [ :suspicious, carla ], by_name["Carla Mena"], "sin teléfono se busca por el nombre"
  end

  test "a phone that doesn't match falls back to a unique name" do
    gabi = counselor("Gabriela", "Núñez Castro", phone: "87777777")
    confirmations = EmailConfirmations.new(sheet([ "Gabriela Nuñez Castro", "gabi@gmail.com", "99999999" ]))

    assert_equal [ :update_by_name ], confirmations.results.map(&:status)
    assert_equal gabi, confirmations.results.first.participant
  end
end
