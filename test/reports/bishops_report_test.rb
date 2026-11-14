require "test_helper"

class BishopsReportTest < ActiveSupport::TestCase
  def counselor(first_name, bishop_name: nil, bishop_email: nil)
    Participant.create!(first_name: first_name, last_name: "Consejero", age: 25, stake: "villa_flor", shirt_number: "m",
                        gender: "H", rol: :consejero, bishop_name: bishop_name, bishop_email: bishop_email)
  end

  setup { Participant.consejero.update_all(contact_info: {}) }

  test "groups counselors under each bishop, ignoring accents, case and spaces, and lists those without one apart" do
    ana = counselor("Ana", bishop_name: "Obispo Pérez", bishop_email: "perez@iglesia.org")
    beto = counselor("Beto", bishop_name: " obispo  perez ")
    carlos = counselor("Carlos", bishop_name: "Obispo Pérez")
    dani = counselor("Dani", bishop_name: "Obispo Álvarez")

    groups = BishopsReport.new.send(:groups)

    assert_equal [ "Álvarez", "Pérez" ], groups.map { _1[:name] }
    assert_equal [ dani ], groups.first[:counselors]
    assert_equal [ ana, beto, carlos ], groups.last[:counselors]
    assert_equal "perez@iglesia.org", groups.last[:email]
    assert_includes BishopsReport.new.send(:without_bishop), participants(:maria)
  end

  test "the same bishop written with and without middle names, second surname or title is one group" do
    ana = counselor("Ana", bishop_name: "Guillermo Torres")
    beto = counselor("Beto", bishop_name: "Obispo Guillermo José Torres Molina", bishop_email: "gtorres@iglesia.org")
    carlos = counselor("Carlos", bishop_name: "guillermo torres molina")
    dani = counselor("Dani", bishop_name: "Guillermo Pérez")
    eva = counselor("Eva", bishop_name: "Hno. Leonel", bishop_email: "gtorres@iglesia.org")
    counselor("Fito", bishop_name: "N/A")

    report = BishopsReport.new
    groups = report.send(:groups)

    torres = groups.find { _1[:name] == "Guillermo José Torres Molina" }
    assert_equal [ ana, beto, carlos, eva ].sort_by(&:id), torres[:counselors].sort_by(&:id), "mismo correo también junta"
    assert_equal "gtorres@iglesia.org", torres[:email]
    assert_equal [ dani ], groups.find { _1[:name] == "Guillermo Pérez" }[:counselors]
    assert_includes report.send(:without_bishop).map(&:first_name), "Fito"
  end

  test "leaves out counselors in reserve and anyone who isn't a counselor" do
    reserved = counselor("Reservado", bishop_name: "Obispo Reserva")
    reserved.reserve!
    participants(:juan).update!(bishop_name: "Obispo Joven")

    report = BishopsReport.new
    assert_empty report.send(:groups)
    assert report.render.start_with?("%PDF-")
    assert_match(/\Aobispos-\d{4}-\d{2}-\d{2}\.pdf\z/, report.filename)
  end
end
