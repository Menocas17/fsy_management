require "test_helper"

class BishopFormsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin")
    @juan = participants(:juan)
  end

  def photo
    fixture_file_upload("tiny.png", "image/png")
  end

  test "the form opens without signing in and lists only the jóvenes of its ward, by name" do
    get bishop_form_path(@link.token)

    assert_response :success
    assert_select "select[data-joven-select] option[value='#{@juan.id}']", text: /Juan Pérez/
    assert_select "select[data-joven-select] option", text: /María García/, count: 0
    assert_select "input[type=file][name='submission[document_photo]'][required]"
    assert_select "input[type=file][name='submission[portrait]']"
    assert_not_includes response.body, "la_rotonda"
  end

  test "a bishop sends a document: it waits for review and touches no ficha" do
    assert_difference -> { DocumentSubmission.pending.count }, 1 do
      post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                  document_number: "001-140310-1000A", document_photo: photo, portrait: photo } }
    end
    assert_redirected_to bishop_form_path(@link.token)
    submission = DocumentSubmission.last
    assert_equal @juan, submission.participant
    assert submission.document_photo.attached?
    assert submission.portrait.attached?
    assert_nil @juan.reload.identity_document

    follow_redirect!
    assert_select "#notice", text: /Recibido: Juan Pérez. ¡Ya mandaste a todos.*Falta confirmar la asistencia de 1/
    assert_select "select[data-joven-select] optgroup[label='Falta confirmar asistencia'] option", text: "Juan Pérez · en revisión · falta asistencia"
  end

  test "the bishop sees who is missing, and after each one the next is already chosen" do
    ana = Participant.create!(first_name: "Ana", last_name: "López", rol: "joven", stake: "bello_horizonte", ward: "la_rotonda",
                              shirt_number: "s", gender: "M", age: 15)

    get bishop_form_path(@link.token)
    assert_select "[data-bishop-progress] [data-sent-count]", text: "0"
    assert_select "[data-missing-count='2']"
    assert_select "select[data-joven-select] option[data-status='falta'][value='#{ana.id}']"

    get bishop_form_path(@link.token, joven: ana.id)
    assert_select "select[data-joven-select] option[selected][value='#{ana.id}']"

    post bishop_form_path(@link.token), params: { submission: { participant_id: ana.id, document_type: "pasaporte",
                                                                document_number: "C123456", document_photo: photo } }
    assert_redirected_to bishop_form_path(@link.token, joven: @juan.id)
    follow_redirect!
    assert_select "#notice", text: "Recibido: Ana López. Sigue Juan Pérez, ya está elegido."
    assert_select "select[data-joven-select] option[selected][value='#{@juan.id}']"
    assert_select "[data-sent-count]", text: "1"
    assert_select "select[data-joven-select] option[data-status='revision']", text: /Ana López/
  end

  test "an approved joven shows as done, a discarded one asks to be sent again" do
    sent = @link.submissions.new(participant: @juan, document_type: :pasaporte, document_number: "C123456")
    sent.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    sent.save!

    sent.discard!(by_name: "Admin")
    get bishop_form_path(@link.token)
    assert_select "select[data-joven-select] option[data-status='reenviar']", text: /Juan Pérez.*volver a enviar/m
    assert_select "[data-missing-count='1']"

    sent.update!(status: :approved)
    @juan.answer_event_attendance!("confirmada", by: "Admin")
    get bishop_form_path(@link.token)
    assert_select "select[data-joven-select] option[data-status='listo']", text: /listo/
    assert_select "[data-missing-count='0']"
    assert_select "[data-progress-percent]", text: "100 %"
    assert_select "[data-progress-pending]", text: "No falta nada"
  end

  test "a joven from another ward can't be chosen through the link" do
    post bishop_form_path(@link.token), params: { submission: { participant_id: participants(:maria).id, document_type: "pasaporte",
                                                                document_number: "C123456", document_photo: photo } }

    assert_response :unprocessable_entity
    assert_equal 0, DocumentSubmission.count
  end

  test "someone not on the list can be named, with their birth date" do
    post bishop_form_path(@link.token), params: { submission: { participant_id: "", typed_name: "Pedro  Ruiz", typed_birth_date: "14/03/2010",
                                                                document_type: "partida", document_number: "Tomo 3 Folio 20", document_photo: photo } }

    submission = DocumentSubmission.last
    assert_nil submission.participant
    assert_equal "Pedro Ruiz", submission.typed_name
    assert_equal Date.new(2010, 3, 14), submission.typed_birth_date
  end

  test "a bad number shows what to fix" do
    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula", document_number: "123", document_photo: photo } }

    assert_response :unprocessable_entity
    assert_includes response.body, "El número no parece una cédula"
    assert_includes response.body, "vuelve a elegir las fotos"
  end

  test "an expired, revoked or made-up link opens nothing" do
    @link.update!(expires_on: Date.current - 1)
    get bishop_form_path(@link.token)
    assert_response :not_found
    assert_includes response.body, "ya no está activo"

    @link.update!(expires_on: Date.current + 1, revoked_at: Time.current)
    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula", document_number: "0011403101000A", document_photo: photo } }
    assert_response :not_found
    assert_equal 0, DocumentSubmission.count

    get bishop_form_path("inventado")
    assert_response :not_found
  end

  test "sending a joven again replaces what was still waiting, and the form says so" do
    first = @link.submissions.new(participant: @juan, document_type: :pasaporte, document_number: "C111111")
    first.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    first.save!

    get bishop_form_path(@link.token)
    assert_select "select[data-joven-select] option[data-status='revision'][value='#{@juan.id}']"
    get bishop_form_path(@link.token, joven: @juan.id)
    assert_select "[data-joven-hint]", text: /reemplaza al anterior/

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "pasaporte",
                                                                document_number: "C222222", document_photo: photo } }
    assert first.reload.discarded?
    assert_equal DocumentSubmission::REPLACED_BY, first.reviewed_by_name
    assert_equal [ "C222222" ], DocumentSubmission.pending.where(participant: @juan).pluck(:document_number)
  end

  test "the optional photo can be removed before sending" do
    get bishop_form_path(@link.token)
    assert_select "[data-photo-field='portrait'] button[data-clear-photo='portrait']"
    assert_select "[data-photo-field='document_photo'] button[data-clear-photo]", 0
  end

  test "a photo-only link asks only for the joven's photo, and the document is never stored" do
    @link.update!(requests: :solo_foto)

    get bishop_form_path(@link.token)
    assert_select "h1", text: "Enviar la foto de un joven"
    assert_select "fieldset[data-document-part][disabled].hidden"
    assert_select "input[type=file][name='submission[portrait]'][required]"

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula", document_number: "001-140310-1000A" } }
    assert_response :unprocessable_entity
    assert_select "p", text: /La foto del joven es obligatoria/

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                document_number: "001-140310-1000A", portrait: photo } }
    submission = DocumentSubmission.last
    assert_not submission.includes_document?
    assert_nil submission.document_number
    assert submission.portrait.attached?
  end

  test "with both asked, a joven whose ficha already has the number is asked only for the photo" do
    @juan.update_columns(identity_document: "0011403101000A")
    ana = Participant.create!(first_name: "Ana", last_name: "López", rol: "joven", stake: "bello_horizonte", ward: "la_rotonda",
                              shirt_number: "s", gender: "M", age: 15)

    get bishop_form_path(@link.token, joven: @juan.id)
    assert_select "option[value='#{@juan.id}'][data-document='0']", text: /Juan Pérez · falta foto/
    assert_select "option[value='#{ana.id}'][data-document='1']", text: "Ana López · falta documento y asistencia"
    assert_select "fieldset[data-document-part][disabled]"
    assert_not_includes response.body, "0011403101000A"

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, portrait: photo } }
    assert_not DocumentSubmission.last.includes_document?

    get bishop_form_path(@link.token, joven: ana.id)
    assert_select "fieldset[data-document-part]:not([disabled])"
    assert_select "input[type=file][name='submission[portrait]'][required]", 0
  end

  test "a document-only link counts as done the jóvenes whose ficha has the number, and has no photo field" do
    @link.update!(requests: :solo_documento)
    @juan.update_columns(identity_document: "0011403101000A")

    get bishop_form_path(@link.token)
    assert_select "select[data-joven-select] option[data-status='asistencia'][data-nothing='1']", text: /Juan Pérez/
    assert_select "[data-missing-count='0']"
    assert_select "select[data-joven-select] option[value='#{@juan.id}']", { count: 1 }, "the bishop still has to say whether they come"
    assert_select "input[name='submission[portrait]']", 0

    assert_no_difference -> { DocumentSubmission.count } do
      post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                  document_number: "001-140310-1000B", document_photo: photo } }
    end
    assert_response :unprocessable_entity
  end

  test "the progress for other open screens answers 204 while nothing changed, and the new list when someone sends" do
    get bishop_form_progress_path(@link.token)
    assert_response :success
    version = response.headers["X-Progress-Version"]
    assert_select "[data-bishop-progress][data-version='#{version}']"

    get bishop_form_progress_path(@link.token, v: version)
    assert_response :no_content

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                document_number: "001-140310-1000A", document_photo: photo } }
    get bishop_form_progress_path(@link.token, v: version)
    assert_response :success
    assert_select "option[value='#{@juan.id}'][data-status='revision']"
  end

  test "before sending, the form learns whether someone else sent that joven since the page opened" do
    opened = 1.minute.ago.to_f
    get bishop_form_status_path(@link.token, joven: @juan.id, visto_en: opened)
    assert_equal false, response.parsed_body["otro"]

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                document_number: "001-140310-1000A", document_photo: photo } }
    get bishop_form_status_path(@link.token, joven: @juan.id, visto_en: opened)
    assert_equal true, response.parsed_body["otro"]
    assert_match(/\A\d{2}:\d{2}\z/, response.parsed_body["hora"])

    get bishop_form_status_path(@link.token, joven: @juan.id, visto_en: Time.current.to_f + 1)
    assert_equal false, response.parsed_body["otro"]
  end

  test "two people on the same link: what the other sent meanwhile is kept unless the sender chose to replace it" do
    opened = 1.minute.ago.to_f
    params = { participant_id: @juan.id, document_type: "cedula", document_number: "001-140310-1000A" }
    post bishop_form_path(@link.token), params: { submission: params.merge(document_photo: photo) }
    first = DocumentSubmission.last

    post bishop_form_path(@link.token), params: { visto_en: opened, submission: params.merge(document_photo: photo) }
    assert first.reload.pending?
    assert_match "el equipo revisa los dos", flash[:notice]

    post bishop_form_path(@link.token), params: { visto_en: opened, reemplazar: "1", submission: params.merge(document_photo: photo) }
    assert first.reload.discarded?
    assert_equal 1, DocumentSubmission.pending.where(participant: @juan).count
  end

  test "a link that asks for the signed permits takes them as photo or PDF, separately from the document" do
    @link.update!(asks_permits: true)
    pdf = fixture_file_upload("manual.pdf", "application/pdf")

    get bishop_form_path(@link.token, joven: @juan.id)
    assert_select "[data-bishop-form-target='permit'][data-kind='registration_form'] input[type=file][accept='image/*,application/pdf']"
    assert_select "select[data-joven-select] option[data-permits='registration_form,authorization']", text: /falta documento, formulario, autorización y asistencia/

    assert_difference -> { DocumentSubmission.pending.count }, 1 do
      post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, registration_form: pdf } }
    end
    permits_only = DocumentSubmission.last
    refute permits_only.includes_document?
    assert permits_only.registration_form.attached?
    assert_equal "Permisos firmados", permits_only.document_type_label

    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                document_number: "001-140310-1000A", document_photo: photo } }
    assert permits_only.reload.pending?, "sending the document later does not replace the permits sent before"
    assert_equal 2, DocumentSubmission.pending.where(participant: @juan).count
  end

  test "a joven with only the document sent still counts as missing, part by part" do
    @link.update!(asks_permits: true)
    post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "cedula",
                                                                document_number: "001-140310-1000A", document_photo: photo } }
    assert_redirected_to bishop_form_path(@link.token, joven: @juan.id)
    follow_redirect!
    assert_select "#notice", text: "Recibido: Juan Pérez. Todavía falta su formulario y autorización."
    assert_select "[data-missing-count='1']"
    assert_select "[data-progress-percent]", text: "25 %"
    assert_select "[data-progress-pending]", text: "Falta inscripción, autorización y asistencia"
    assert_select "[data-part-progress='document']", text: /Ya llegó de 1 de 1.*No falta nadie/m
    assert_select "[data-part-progress='registration_form']", text: /Todavía no llega de nadie.*Falta 1/m
    option = css_select("select[data-joven-select] option[data-status='falta'][value='#{@juan.id}']").first
    assert_equal "identity", option["data-held"]
    assert_equal %w[revision falta falta falta], JSON.parse(option["data-parts"]).pluck("state")
    assert_not_includes response.body, "0011403101000A"

    @link.submissions.last.discard!(by_name: "Admin")
    get bishop_form_path(@link.token)
    assert_select "option[value='#{@juan.id}'][data-status='reenviar']"
  end

  test "a link for the permits only asks nothing of identity, and a joven with both on the ficha is done" do
    link = BishopLink.create!(ward: "la_rotonda", expires_on: Date.current + 10, created_by_name: "Admin", requests: :ninguno)
    assert link.asks_permits?

    get bishop_form_path(link.token)
    assert_select "input[name='submission[document_photo]']", 0
    assert_select "input[name='submission[portrait]']", 0

    post bishop_form_path(link.token), params: { submission: { participant_id: @juan.id } }
    assert_response :unprocessable_entity

    @juan.signed_registration_form.attach(io: file_fixture("manual.pdf").open, filename: "f.pdf", content_type: "application/pdf")
    @juan.signed_authorization.attach(io: file_fixture("tiny.png").open, filename: "a.png", content_type: "image/png")
    get bishop_form_path(link.token)
    assert_select "select[data-joven-select] option[data-status='asistencia'][data-nothing='1']", text: /Juan Pérez/
  end

  test "the bishop says who comes: it is saved on the ficha, logged, and a joven isn't ready without it" do
    get bishop_form_path(@link.token)
    assert_select "[data-unanswered-count='1']"
    assert_select "select[data-joven-select] option[value='#{@juan.id}']:not([data-attendance])"
    version = css_select("[data-bishop-progress]").first["data-version"]

    assert_difference -> { AuditLog.where(category: :participantes, target_id: @juan.id).count }, 1 do
      2.times { patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "confirmada" } }
    end
    assert_response :success
    assert_select "option[value='#{@juan.id}'][data-attendance='confirmada']"
    assert_select "[data-unanswered-count='0']"
    assert @juan.reload.event_attendance_confirmada?
    assert_equal "Enlace de Barrio La Rotonda", @juan.event_attendance_by

    get bishop_form_progress_path(@link.token, v: version)
    assert_response :success, "whoever else has the link open sees the answer"

    @juan.answer_event_attendance!(nil, by: nil)
    sent = @link.submissions.new(participant: @juan, document_type: :pasaporte, document_number: "C123456", status: :approved)
    sent.document_photo.attach(io: file_fixture("tiny.png").open, filename: "d.png", content_type: "image/png")
    sent.save!
    get bishop_form_path(@link.token)
    assert_select "select[data-joven-select] option[data-status='asistencia']", text: /falta asistencia/
  end

  test "an attendance-only link shows nothing of documents, takes none and counts who was answered" do
    @link.update!(requests: :solo_asistencia, asks_permits: true)
    refute @link.asks_permits?

    get bishop_form_path(@link.token)
    assert_response :success
    assert_select "h1", text: "Confirmar la asistencia"
    assert_select "[data-attendance-question]"
    assert_select "input[type=file], [data-documents-part], button[type=submit], [name='submission[typed_name]'], [data-sent-count]", 0
    assert_select "[data-answered-count]", text: "0"
    assert_select "select[data-joven-select] option[data-status='asistencia']", text: /Juan Pérez/

    assert_no_difference -> { DocumentSubmission.count } do
      post bishop_form_path(@link.token), params: { submission: { participant_id: @juan.id, document_type: "pasaporte",
                                                                  document_number: "C123456", document_photo: photo } }
    end
    assert_redirected_to bishop_form_path(@link.token)

    patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "confirmada" }
    assert_select "[data-answered-count]", text: "1"
    assert_select "optgroup[label='Confirmados'] option[data-status='asistira']", text: "Juan Pérez · asistirá"
  end

  test "a joven who isn't coming is no longer missing, and can still be changed" do
    patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "no_asistira" }
    assert_response :success
    get bishop_form_path(@link.token, joven: @juan.id)
    assert_select "[data-missing-count='0']"
    assert_select "fieldset[data-documents-part][disabled]"
    assert_select "select[data-joven-select] option[data-status='no_asistira']", text: /no asistirá/
    assert_select "select[data-joven-select] optgroup[label='No asistirán'] option", text: /Juan Pérez/

    patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "confirmada" }
    assert @juan.reload.event_attendance_confirmada?
  end

  test "attendance is only answered for the link's ward, with a valid answer and an active link" do
    patch bishop_form_attendance_path(@link.token), params: { joven: participants(:maria).id, asistencia: "confirmada" }
    assert_response :not_found
    patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "otra" }
    assert_response :unprocessable_entity
    @link.revoke!
    patch bishop_form_attendance_path(@link.token), params: { joven: @juan.id, asistencia: "confirmada" }
    assert_response :not_found
    assert_nil @juan.reload.event_attendance
  end
end
