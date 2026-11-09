require "test_helper"

class AccountInvitationsTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @maria = participants(:maria)
    @maria.update!(email_address: " Maria@Correo.com ")
  end

  test "lists who would get it and creates nothing until run" do
    sin_correo = Participant.create!(first_name: "Ana", last_name: "Sin correo", rol: :consejero, gender: "M", age: 30,
                                     shirt_number: "m", stake: "las_americas")
    invitations = AccountInvitations.new(roles: %w[consejero])

    assert_equal [ [ @maria, "maria@correo.com" ] ], invitations.invited
    assert_equal [ sin_correo ], invitations.without_email
    assert_nil @maria.reload.user, "nothing is created before running it"
  end

  test "run creates the account, mails the link once and logs it" do
    created, failed = nil
    assert_enqueued_emails 1 do
      assert_difference -> { AuditLog.where(category: :cuentas).count }, 1 do
        created, failed = AccountInvitations.new(roles: :consejero).run
      end
    end

    assert_equal 1, created.size
    assert_empty failed
    assert_equal "maria@correo.com", @maria.reload.user.email_address
    assert_empty AccountInvitations.new(roles: :consejero).invited, "an account isn't created twice"
  end

  test "skips an email another account already uses and respects the limit" do
    otra = Participant.create!(first_name: "Eva", last_name: "Repetida", rol: :consejero, gender: "M", age: 30,
                               shirt_number: "m", stake: "las_americas", email_address: "admin@fsy.com")
    invitations = AccountInvitations.new(roles: :consejero, limit: 0)

    assert_equal [ [ otra, "admin@fsy.com" ] ], invitations.email_taken
    assert_empty invitations.invited
    assert_equal 1, invitations.left_for_later
  end

  test "rejects an unknown role" do
    assert_raises(ArgumentError) { AccountInvitations.new(roles: :auxiliares) }
  end
end
