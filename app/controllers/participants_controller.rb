class ParticipantsController < ApplicationController
  allow_jovenes only: %i[myprofile show edit update]
  before_action :set_participant, only: %i[show edit update destroy]
  before_action :require_jovenes_revealed!, only: :index
  before_action :require_counselor_company_revealed!, only: :staff
  before_action :require_company_revealed_for_participant!, only: %i[show edit update]
  before_action :require_own_ficha_for_jovenes!, only: %i[show edit update]
  before_action :require_participant_delete!, only: [ :destroy ]
  before_action :require_participant_create!, only: %i[new create]
  before_action :require_participant_edit!, only: %i[edit update]

  # Sin with_attached_avatar: la lista precarga solo las fotos que no tiene guardadas (preload_thumbs).
  # .pdf: la misma lista con sus filtros, entera y sin paginar, para imprimir lo que se está viendo.
  def index
    respond_to do |format|
      format.html { @pagy, @participants = pagy(filtered_jovenes) }
      format.pdf { send_list_report(filtered_jovenes, staff: false) }
    end
  end

  def staff
    respond_to do |format|
      format.html { @pagy, @participants = pagy(filtered_staff) }
      format.pdf { send_list_report(filtered_staff, staff: true) }
    end
  end

  def myprofile
    @participant = Current.user&.participant
  end

  def show
  end

  def new
    @participant = Participant.new
  end

  def create
    @participant = Participant.new(participant_params)
    # Logística con la bandera Registro inscribe jóvenes y el director de logística a su comité: nadie registra fuera de su alcance.
    return redirect_to(participants_path, alert: "No estás autorizado para registrar este tipo de participante") unless can_edit_participant?(@participant)

    if @participant.save
      record_audit!(category: :participantes, action: "created", target: @participant, summary: "Registró a #{@participant.full_name}")
      redirect_to @participant
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    @participant.assign_attributes(participant_params)
    # Un cambio no puede sacar la ficha del alcance de quien lo hace (cambiarle el rol para escalar, por ejemplo).
    return redirect_to(participant_path(@participant), alert: "No estás autorizado para realizar este cambio") unless can_edit_participant?(@participant)

    if @participant.save
      audit_participant_update
      if params[:from] == "myprofile"
        redirect_to myprofile_participants_path(from: params[:from]), notice: "Actualizado exitosamente."
      else
        target_return = case params[:from]
        when "staff" then staff_participants_path
        when "jovenes" then participants_path
        else dashboard_path
        end
        redirect_to participant_path(@participant, from: params[:from], volver: target_return), notice: "Actualizado exitosamente."
      end
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    # Si no se pudo borrar, el Historial no anota que se borró.
    unless @participant.destroy
      return redirect_to participant_path(@participant), alert: "No se pudo borrar: #{@participant.errors.full_messages.to_sentence.presence || "inténtalo de nuevo"}."
    end

    record_audit!(category: :participantes, action: "destroyed", target: @participant, summary: "Eliminó el registro de #{@participant.full_name}")
    redirect_to participants_path, status: :see_other, notice: "El registro fue borrado exitosamente"
  end

  private
  # Las listas de Jóvenes y Staff con lo que traen sus filtros: la página y su versión para imprimir.
  def filtered_jovenes
    Participant.jovenes.includes(:company)
               .then { |scope| params[:query].present? ? scope.search_full_name(params[:query]) : scope }
               .by_stake(params[:stake]).by_ward(params[:ward]).by_gender(params[:gender]).by_company(params[:company])
               .by_care(params[:care], emotional: can_filter_emotional_information?)
               .then { |scope| pending_filter_scope(scope, staff: false) }
               .order(:first_name, :last_name, :id)
  end

  def filtered_staff
    Participant.staff.includes(:company)
               .then { |scope| params[:query].present? ? scope.search_full_name(params[:query]) : scope }
               .by_stake(params[:stake]).by_ward(params[:ward]).by_gender(params[:gender]).by_company(params[:company])
               .by_role(params[:rol])
               .then { |scope| pending_filter_scope(scope, staff: true) }
               .order(:first_name, :last_name, :id)
  end

  # Un pendiente que esta persona no puede filtrar (el de cuentas, sin administrarlas) se ignora.
  def pending_filter_scope(scope, staff:)
    pending_filters(staff: staff).key?(params[:pendiente]) ? scope.by_pending(params[:pendiente]) : scope
  end

  def send_list_report(participants, staff:)
    report = ParticipantListReport.new(participants, staff: staff, care: (params[:care] unless staff),
                                       filters: list_filter_labels(staff),
                                       company_label: ->(person) { helpers.company_label_for(person) })
    send_data report.render, filename: report.filename, type: "application/pdf", disposition: "inline"
  end

  def list_filter_labels(staff)
    labels = helpers.active_participant_filters(staff: staff).map { |filter| filter[:label] }
    params[:query].present? ? [ "Búsqueda «#{params[:query].to_s.strip}»", *labels ] : labels
  end

  FIELD_LABELS = {
    "first_name" => "nombre", "last_name" => "apellido", "preferred_name" => "nombre que se prefiere",
    "birth_date" => "fecha de nacimiento", "rol" => "rol", "stake" => "estaca", "other_stake" => "estaca",
    "ward" => "barrio", "other_ward" => "barrio", "gender" => "género", "shirt_number" => "talla", "identity_document" => "identificación",
    "room" => "cuarto", "company_id" => "compañía", "additional_instructions" => "notas", "logistics_area_id" => "área de logística",
    "contact_info" => {
      "phone_number" => "teléfono", "email_address" => "correo", "emergency_contact_number" => "contacto de emergencia",
      "emergency_contact_name" => "contacto de emergencia", "emergency_contact_relation" => "contacto de emergencia",
      "emergency_contact_email" => "contacto de emergencia", "emergency_contact_2_number" => "segundo contacto de emergencia",
      "emergency_contact_2_name" => "segundo contacto de emergencia", "emergency_contact_2_relation" => "segundo contacto de emergencia",
      "emergency_contact_2_email" => "segundo contacto de emergencia", "bishop_name" => "obispo", "bishop_email" => "obispo"
    },
    "medical_info" => {
      "medical_information" => "información médica", "emotional_information" => "información emocional",
      "diet" => "dieta", "additional_medical_notes" => "notas médicas"
    },
    "person_in_charge" => { "m_person_in_charge" => "consejeros", "h_person_in_charge" => "consejeros" }
  }.freeze

  def audit_participant_update
    fields = changed_field_labels(@participant, FIELD_LABELS)
    fields << "foto" if params.dig(:participant, :avatar).present?
    return if fields.empty?

    record_audit!(category: :participantes, action: "updated", target: @participant,
                  summary: "Actualizó #{spanish_list(fields)} de #{@participant.full_name}")
  end

  def set_participant
    # En el tutorial, la ficha de un joven de práctica se puede ver (solo ver: no hay quien la edite).
    @participant = (practice_participant(params[:id]) if action_name == "show") || Participant.find(params[:id])
  end

  # El joven abre solo su propia ficha (JovenAccess): las de los demás, con sus datos médicos, son del staff.
  def require_own_ficha_for_jovenes!
    redirect_to dashboard_path, alert: JovenAccess::NOTICE if joven_signed_in? && @participant != Current.user.participant
  end

  # Con los jóvenes cerrados (CompanyRevealGate), el staff sin acceso total no abre fichas de jóvenes; con las
  # compañías cerradas, el consejero ninguna ajena.
  def require_company_revealed_for_participant!
    return if @participant == Current.user&.participant

    require_participant_revealed!(@participant)
  end

  def participant_params
    params.expect(participant: allowed_participant_attributes(@participant))
  end
end
