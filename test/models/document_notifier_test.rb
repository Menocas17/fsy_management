require "test_helper"
require "fugit"

class DocumentNotifierTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @juan = participants(:juan)
    @rosa = Participant.create!(first_name: "Rosa", last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                                shirt_number: "m", gender: "M", rol: :auxiliar)
    StakeFollower.create!(participant: @rosa, stake: "bello_horizonte")
    @start = Rails.configuration.x.event_start_on
  end

  test "the last two weeks before the event, every morning and evening, whoever follows a stake hears what's missing" do
    assert_empty DocumentNotifier.send_reminder(at(15, 8))

    alerts = DocumentNotifier.send_reminder(at(3, 8))
    assert_equal 1, alerts.size
    alert = alerts.first
    assert_equal [ @rosa.id ], alert.recipient_ids
    assert alert.source_documentos?
    assert alert.priority_critica?
    assert_empty alert.email_recipients, "nunca sale por correo"
    assert_match(/Faltan 3 días/, alert.body)
    assert_equal "/documentos-obispos/avance/bello_horizonte", alert.link_path

    assert_empty DocumentNotifier.send_reminder(at(3, 8)), "una sola vez por turno"
    assert_equal 1, DocumentNotifier.send_reminder(at(3, 20)).size
    assert_empty DocumentNotifier.send_reminder(at(3, 20))
    assert_equal 1, DocumentNotifier.send_reminder(at(2, 8)).size
    assert_empty DocumentNotifier.send_reminder(at(0, 8))
  end

  test "the reminder is important until the last three days, when it turns critical" do
    assert DocumentNotifier.send_reminder(at(14, 8)).first.priority_importante?
    assert DocumentNotifier.send_reminder(at(4, 20)).first.priority_importante?
    assert DocumentNotifier.send_reminder(at(3, 8)).first.priority_critica?
  end

  test "the reminder reaches the phones of whoever follows the stake, and no mail goes out" do
    account = User.create!(participant: @rosa, email_address: "rosa@example.com", password: "Clave-de-prueba-123")
    alert = nil
    assert_enqueued_with(job: PushNotificationJob) { assert_no_enqueued_emails { alert = DocumentNotifier.send_reminder(at(10, 8)).first } }
    assert_equal [ account.id ], alert.push_recipients.ids
  end

  test "a stake with everything ready gets no reminder" do
    Participant.jovenes.where.not(stake: "bello_horizonte").delete_all
    Participant.jovenes.where(stake: "bello_horizonte").find_each { |joven| complete!(joven) }

    assert_empty DocumentNotifier.send_reminder(at(5, 8))
  end

  test "a ward that completes its documents is announced once to whoever follows its stake" do
    assert_empty DocumentNotifier.ward_completions, "la primera vez solo toma nota"

    jovenes = Participant.jovenes.where(stake: "bello_horizonte", ward: "la_rotonda").to_a
    jovenes.first(jovenes.size - 1).each { |joven| complete!(joven) }
    assert_empty DocumentNotifier.ward_completions

    complete!(jovenes.last)
    alerts = DocumentNotifier.ward_completions
    assert_equal 1, alerts.size
    assert_match(/La Rotonda completó sus documentos/, alerts.first.title)
    assert_equal [ @rosa.id ], alerts.first.recipient_ids
    assert_empty DocumentNotifier.ward_completions

    jovenes.last.signed_authorization.purge
    assert_empty DocumentNotifier.ward_completions
    complete!(jovenes.last.reload)
    assert_equal 1, DocumentNotifier.ward_completions.size, "si vuelve a quedar completo se avisa de nuevo"
  end

  test "the reminder goes out at 8:00 in the morning and at 8:00 in the evening, Nicaragua time" do
    schedule = Rails.application.config_for(:recurring, env: "production")[:document_reminder][:schedule]
    cron = Fugit.parse_cron(schedule)
    first = cron.next_time(at(3, 0).to_s)
    second = cron.next_time(first)

    assert_equal [ at(3, 8), at(3, 20) ], [ first, second ].map { |time| Time.zone.at(time.to_i) }
  end

  private
    def at(days_before, hour) = (@start - days_before).in_time_zone.change(hour: hour)

    def complete!(joven)
      joven.update_columns(identity_document: "C#{SecureRandom.hex(3)}", event_attendance: :confirmada)
      joven.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
      joven.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    end
end
