require "test_helper"

class JovenesResetTest < ActiveSupport::TestCase
  test "deletes every joven with what hangs from them, and keeps the staff, the companies and the practice jóvenes" do
    company = Company.create!(number: 1, auxiliar_company: AuxiliarCompany.create!(name: "Auxiliar Alfa"))
    joven = participants(:juan)
    joven.update!(company: company)
    counselor = participants(:maria)
    User.create!(email_address: "juan@example.com", password: "Una-clave-larga-123", participant: joven)
    Checkin.register(participant: joven, recorded_by: counselor)
    InfirmaryVisit.announce(joven, by: counselor, reason: "malestar").save!
    practice = Participant.create!(first_name: "Práctica", last_name: "Uno", age: 15, shirt_number: "m", gender: "H",
                                   rol: "joven", stake: "villa_flor", practice: true)

    output = StringIO.new
    assert_equal 1, JovenesReset.new(out: output).run

    assert_equal 0, Participant.joven.count
    assert Participant.exists?(counselor.id), "the staff stays"
    assert Company.exists?(company.id), "the companies stay"
    assert Participant.unscoped.exists?(practice.id), "the tutorial's practice jóvenes stay"
    assert_not User.exists?(email_address: "juan@example.com")
    assert User.exists?(users(:one).id)
    assert_equal [ 0, 0 ], [ Checkin.count, InfirmaryVisit.count ]
    assert_equal "Borró a todos los jóvenes (1) para volver a cargarlos", AuditLog.last.summary
    assert_includes output.string, "Listo: 1 jóvenes borrados."
  end
end
