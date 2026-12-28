require "test_helper"

class DocumentNotifierTest < ActiveSupport::TestCase
  setup do
    @juan = participants(:juan)
    @rosa = Participant.create!(first_name: "Rosa", last_name: "Prueba", age: 30, stake: "bello_horizonte", ward: "la_rotonda",
                                shirt_number: "m", gender: "M", rol: :auxiliar)
    StakeFollower.create!(participant: @rosa, stake: "bello_horizonte")
    @start = Rails.configuration.x.event_start_on
  end

  test "the last two weeks before the event, once a day, whoever follows a stake hears what's missing" do
    assert_empty DocumentNotifier.daily_reminder(@start - 15)

    alerts = DocumentNotifier.daily_reminder(@start - 3)
    assert_equal 1, alerts.size
    alert = alerts.first
    assert_equal [ @rosa.id ], alert.recipient_ids
    assert alert.source_documentos?
    assert alert.priority_importante?
    assert_match(/Faltan 3 días/, alert.body)
    assert_equal "/documentos-obispos/avance/bello_horizonte", alert.link_path

    assert_empty DocumentNotifier.daily_reminder(@start - 3), "una sola vez por día"
    assert_equal 1, DocumentNotifier.daily_reminder(@start - 2).size
    assert_empty DocumentNotifier.daily_reminder(@start)
  end

  test "a stake with everything ready gets no reminder" do
    Participant.jovenes.where.not(stake: "bello_horizonte").delete_all
    Participant.jovenes.where(stake: "bello_horizonte").find_each { |joven| complete!(joven) }

    assert_empty DocumentNotifier.daily_reminder(@start - 5)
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

  private
    def complete!(joven)
      joven.update_columns(identity_document: "C#{SecureRandom.hex(3)}", event_attendance: :confirmada)
      joven.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
      joven.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    end
end
