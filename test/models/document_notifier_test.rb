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

  test "the reminder reaches the phones of whoever follows the stake morning and evening, by email only in the morning" do
    account = account_for(@rosa)

    assert_enqueued_with(job: PushNotificationJob) do
      assert_enqueued_emails(1) { assert_equal [ account.id ], DocumentNotifier.send_reminder(at(10, 8)).first.push_recipients.ids }
    end
    assert_enqueued_with(job: PushNotificationJob) do
      assert_no_enqueued_emails { assert_equal 1, DocumentNotifier.send_reminder(at(10, 20)).size }
    end
  end

  test "whoever follows several stakes gets one single email with their own only" do
    rosa = account_for(@rosa)
    [ "villa_flor", "las_americas" ].each_with_index do |stake, index|
      Participant.create!(first_name: "Joven#{index}", last_name: "Prueba", age: 15, stake: stake, ward: Participant::WARDS_BY_STAKE[stake].first,
                          shirt_number: "m", gender: "M", rol: :joven)
    end
    StakeFollower.create!(participant: @rosa, stake: "villa_flor")
    other = Participant.create!(first_name: "Ana", last_name: "Prueba", age: 30, stake: "las_americas", ward: "las_americas",
                                shirt_number: "m", gender: "M", rol: :auxiliar)
    StakeFollower.create!(participant: other, stake: "las_americas")

    alerts = nil
    assert_enqueued_emails(1) { alerts = DocumentNotifier.send_reminder(at(10, 8)) }
    assert_equal 3, alerts.size
    own = alerts.select { |alert| alert.recipient_ids == [ @rosa.id ] }
    assert_enqueued_email_with DocumentsMailer, :reminder, args: [ rosa, own ]

    mail = DocumentsMailer.reminder(rosa, own)
    assert_equal [ "rosa@example.com" ], mail.to
    assert_match(/2 de tus estacas/, mail.subject)
    [ mail.html_part, mail.text_part ].each do |part|
      body = part.decoded
      assert_includes body, "http://example.com/documentos-obispos/avance/bello_horizonte"
      assert_includes body, "http://example.com/documentos-obispos/avance/villa_flor"
      assert_not_includes body, "las_americas"
    end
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
    def account_for(participant)
      User.create!(participant: participant, email_address: "rosa@example.com", password: "Clave-de-prueba-123")
    end

    def at(days_before, hour) = (@start - days_before).in_time_zone.change(hour: hour)

    def complete!(joven)
      joven.update_columns(identity_document: "C#{SecureRandom.hex(3)}", event_attendance: :confirmada)
      joven.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
      joven.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    end
end
