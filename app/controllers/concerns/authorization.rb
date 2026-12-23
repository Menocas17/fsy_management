module Authorization
  extend ActiveSupport::Concern

  included do
    helper_method :can_view_companies?, :full_company_access?, :can_edit_auxiliar_company?, :can_edit_company?,
                  :can_edit_company_staffing?, :can_edit_auxiliar_company_staffing?, :company_edit_level,
                  :auxiliar_company_edit_level,
                  :can_manage_staff?, :can_manage_alerts?, :can_manage_agenda?, :can_assign_to?,
                  :can_edit_participant?, :can_create_participants?, :can_delete_participant?, :can_edit_full_profile?,
                  :can_view_reports?, :can_view_participant_reports?, :can_view_logistics_reports?, :can_import_participants?,
                  :can_view_inventory?, :can_adjust_inventory?, :can_manage_inventories?, :can_check_in?, :can_manage_logistics_areas?,
                  :can_view_finances?, :can_operate_finances?, :can_approve_expenses?, :can_configure_finances?,
                  :can_manage_accounts?, :can_create_account_for?, :can_reset_account_of?,
                  :can_view_night_attendance?, :night_attendance_gender_for, :can_open_night_attendance?,
                  :can_take_night_attendance?, :own_night_attendance_lists,
                  :can_view_infirmary?, :can_operate_infirmary?, :can_announce_infirmary?, :can_read_infirmary_notes?,
                  :can_cancel_infirmary_visit?, :can_read_emotional_information?, :can_filter_emotional_information?,
                  :can_import_staffing?, :can_view_rooms?, :can_manage_rooms?, :can_suggest_company?,
                  :can_manage_reserve?, :can_reserve_participant?, :pending_filters, :can_view_event_readiness?,
                  :can_manage_survey?
  end

  # Todo el mundo ve el sistema completo; quién edita qué se decide ficha por ficha más abajo.
  def can_view_companies?
    Current.user.present?
  end

  # Acceso total: superadmin, el matrimonio director y los coordinadores.
  def full_company_access?
    Current.user&.full_access? || false
  end

  # Participantes ---------------------------------------------------------------
  # La cadena de mando: el director de logística manda sobre su comité, logística con la bandera Registro sobre
  # los jóvenes,
  # el auxiliar y el consejero asistente sobre los jóvenes de su rama y el consejero sobre los de su compañía. Todos
  # sobre su propia ficha.
  # Un joven de práctica (tutorial) no lo edita, borra ni asigna nadie: solo se mira.
  def can_edit_participant?(participant)
    return false if Current.user.nil? || participant.nil? || participant.practice?
    return true if full_company_access?

    actor = Current.user.participant
    return false if actor.nil?
    return true if actor.id == participant.id

    case actor.rol.to_s
    when "director_logistica" then participant.logistica? || participant.director_logistica?
    when "logistica"          then Current.user.checkin_member? && participant.joven?
    when "auxiliar", "consejero_asistente" then participant.joven? && actor.auxiliar_scope[:companies].map(&:id).include?(participant.company_id)
    when "consejero"          then participant.joven? && actor.counselor_scope.map(&:id).include?(participant.company_id)
    else false
    end
  end

  # Logística con la bandera Registro inscribe jóvenes y el director de logística a su comité; qué rol puede
  # darles lo vuelve a verificar can_edit_participant? sobre la ficha ya armada.
  def can_create_participants?
    return true if full_company_access?

    Current.user&.checkin_member? || Current.user&.participant&.director_logistica? || false
  end

  def can_delete_participant?(participant)
    return false if Current.user.nil? || participant.nil? || participant.practice?
    return true if full_company_access?

    actor = Current.user.participant
    (actor&.director_logistica? && (participant.logistica? || participant.director_logistica?)) || false
  end

  # Nombre, rol, compañía y demás datos de identidad; el resto solo toca contacto, salud y logística del joven.
  def can_edit_full_profile?(participant)
    allowed_participant_attributes(participant).include?(:rol)
  end

  # Compañías -------------------------------------------------------------------
  # :full   → datos, rama y personal (acceso total)
  # :branch → datos y personal de las compañías de su rama, sin moverlas de rama (auxiliar)
  # :name   → solo el nombre que eligen los participantes (consejero)
  def company_edit_level(company)
    return :none if Current.user.nil? || company.nil?
    return :full if full_company_access?

    actor = Current.user.participant
    return :none if actor.nil?

    case actor.rol.to_s
    when "auxiliar", "consejero_asistente" then actor.auxiliar_scope[:companies].include?(company) ? :branch : :none
    when "consejero" then actor.counselor_scope.include?(company) ? :name : :none
    else :none
    end
  end

  def can_edit_company?(company)
    company_edit_level(company) != :none
  end

  def can_edit_company_staffing?(company)
    %i[full branch].include?(company_edit_level(company))
  end

  # El auxiliar (y el consejero asistente) solo renombra su propia compañía auxiliar; coordinadores, auxiliares y
  # consejeros asistentes los asigna quien tiene acceso total.
  def auxiliar_company_edit_level(auxiliar_company)
    return :none if Current.user.nil? || auxiliar_company.nil?
    return :full if full_company_access?

    actor = Current.user.participant
    actor&.branch_staff? && actor.auxiliar_companies.include?(auxiliar_company) ? :name : :none
  end

  def can_edit_auxiliar_company?(auxiliar_company)
    auxiliar_company_edit_level(auxiliar_company) != :none
  end

  def can_edit_auxiliar_company_staffing?(auxiliar_company)
    auxiliar_company_edit_level(auxiliar_company) == :full
  end

  def can_manage_staff?
    full_company_access?
  end

  # Cuentas ---------------------------------------------------------------------
  # El matrimonio director, los coordinadores, el director de logística y el superadmin crean la cuenta de
  # cualquier ficha y la restablecen (la persona elige otra con el enlace que le llega por correo). Restablecer
  # deja a alguien afuera hasta que abra ese correo, así que nadie lo hace sobre una cuenta con más poder que
  # la suya: la del director o un coordinador solo la toca el acceso total. La propia no se restablece: para
  # eso está «Cambiar contraseña».
  def can_manage_accounts?
    Current.user&.account_manager? || false
  end

  def can_create_account_for?(participant)
    participant.present? && participant.user.nil? && can_handle_account_of?(participant)
  end

  def can_reset_account_of?(participant)
    participant&.user.present? && participant.user != Current.user && can_handle_account_of?(participant)
  end

  # Áreas de logística -----------------------------------------------------------
  # El director de logística las arma (y decide quién registra, quién lleva las finanzas y quién
  # alimentación); el acceso total también.
  def can_manage_logistics_areas?
    Current.user&.logistics_areas_manager? || false
  end

  # Registro de llegadas ---------------------------------------------------------
  # Consultar una ficha escaneando la puede hacer cualquiera del staff; registrar la llegada, solo
  # el acceso total, el director de logística y el comité de logística marcado para el
  # registro. Quien registra también anula (CheckinsController#void).
  def can_check_in?
    Current.user&.checkin_registrar? || false
  end

  # Asistencia nocturna -------------------------------------------------------
  def can_view_night_attendance?
    Current.user&.night_attendance_viewer? || false
  end

  # Qué lista de esta compañía le toca pasar a quien entra, o nil: el consejero, la de su género en su
  # compañía; el auxiliar, la de su género en las compañías de su rama (cuando falta el consejero); el consejero
  # asistente, igual que el auxiliar.
  def night_attendance_gender_for(company)
    actor = Current.user&.participant
    return if actor.nil? || company.nil? || actor.gender.blank?

    in_reach = case actor.rol.to_s
    when "consejero" then actor.counselor_scope.include?(company)
    when "auxiliar", "consejero_asistente" then actor.auxiliar_scope[:companies].include?(company)
    else false
    end
    actor.gender if in_reach
  end

  def can_open_night_attendance?(company)
    can_view_night_attendance? || night_attendance_gender_for(company).present?
  end

  # Pasar una lista: la de su género, y solo la de esta noche. El acceso total pasa cualquiera de esta noche,
  # también la de prueba (antes del evento).
  def can_take_night_attendance?(company, gender, night)
    return false unless night == NightAttendance.current_night
    return true if full_company_access?

    night_attendance_gender_for(company) == gender.to_s
  end

  # Las listas del Conteo que esta persona pasa esta noche, como [compañía, género]: el consejero la de su
  # compañía; el auxiliar (o el asistente) las de su rama donde falta el consejero de su género. Con los jóvenes
  # cerrados, ninguna. Para el inicio durante la semana y las páginas que el teléfono guarda sin señal.
  def own_night_attendance_lists
    @own_night_attendance_lists ||= begin
      me = Current.user&.participant
      if me.nil? || Current.user.jovenes_hidden?
        []
      else
        companies = case me.rol.to_s
        when "consejero" then me.counselor_scope.to_a
        when "auxiliar", "consejero_asistente" then me.auxiliar_scope[:companies].to_a
        else []
        end
        night = NightAttendance.current_night
        covered = Membership.consejero.where(associable_type: "Company", associable_id: companies.map(&:id)).pluck(:associable_id, :gender).to_set
        companies.sort_by { |company| company.number.to_i }.filter_map do |company|
          gender = night_attendance_gender_for(company)
          next unless gender && can_take_night_attendance?(company, gender, night)
          next if !me.consejero? && covered.include?([ company.id, Participant.genders[gender] ])

          [ company, gender ]
        end
      end
    end
  end

  # Quien puede ponerle compañía a un joven (acceso total, registro y el director de logística) ve las sugeridas.
  def can_suggest_company?
    allowed_participant_attributes(Participant.new(rol: "joven")).include?(:company_id)
  end

  # Reserva -------------------------------------------------------------------
  # Mandar consejeros a la reserva, devolverlos o borrarlos de ahí: solo acceso total.
  def can_manage_reserve?
    Current.user&.reserve_manager? || false
  end

  def can_reserve_participant?(participant)
    can_manage_reserve? && participant&.reservable? || false
  end

  # Cuartos -------------------------------------------------------------------
  # El tablero de cuartos lo ve todo el staff; ordenarlos y configurar el hotel, el acceso total y el director
  # de logística.
  def can_view_rooms?
    Current.user&.rooms_viewer? || false
  end

  def can_manage_rooms?
    Current.user&.rooms_manager? || false
  end

  # Enfermería ----------------------------------------------------------------
  # El tablero lo ve todo el staff. Ingresar, confirmar la entrada, dar de alta y escribir la ficha es de
  # enfermería (el área con la bandera nursing); el consejero o el auxiliar del joven solo avisan que lo llevan.
  def can_view_infirmary?
    Current.user&.infirmary_viewer? || false
  end

  def can_operate_infirmary?
    Current.user&.infirmary_operator? || false
  end

  def can_announce_infirmary?(joven)
    joven&.joven? && infirmary_care_team?(joven) || false
  end

  # Las notas clínicas son información médica de un menor: las leen enfermería, el matrimonio director y quienes
  # lo cuidan (sus consejeros y los auxiliares de su rama). El resto del staff ve quién está y por qué motivo.
  def can_read_infirmary_notes?(joven)
    return false if Current.user.nil? || joven.nil?
    return true if can_operate_infirmary? || Current.user.participant&.director?

    infirmary_care_team?(joven)
  end

  # La información emocional de la inscripción: la leen (y la escriben) quienes leen las notas de enfermería
  # de esa persona, y ella misma. Al registrar una ficha nueva todavía no hay a quién cuidar: enfermería y la dirección.
  def can_read_emotional_information?(participant)
    return false if Current.user.nil?
    return can_operate_infirmary? || Current.user.participant&.director? || false if participant.nil? || participant.new_record?

    Current.user.participant_id == participant.id || can_read_infirmary_notes?(participant)
  end

  # Buscar a todos los jóvenes con información emocional: solo el matrimonio director, los coordinadores y el
  # superadmin, que cuidan de todos. Los demás la leen ficha por ficha, si les toca.
  def can_filter_emotional_information?
    Current.user&.full_access? || false
  end

  # El filtro «Pendientes» de las listas: a los jóvenes, lo que falta en su ficha (cualquiera que abra la lista);
  # al staff, su cuenta, que solo filtra quien administra cuentas (User#account_manager?).
  def pending_filters(staff:)
    return Participant::JOVEN_PENDING_FILTERS unless staff

    Current.user&.account_manager? ? Participant::STAFF_PENDING_FILTERS : {}
  end

  # El panel «Preparación del evento» del inicio: la coordinación del evento (User#event_readiness_viewer?).
  def can_view_event_readiness?
    Current.user&.event_readiness_viewer? || false
  end

  # Un aviso que todavía no llega se puede retirar: quien lo dio o enfermería.
  def can_cancel_infirmary_visit?(visit)
    return false unless visit&.en_camino?

    can_operate_infirmary? || (visit.announced_by_id.present? && visit.announced_by_id == Current.user&.participant_id)
  end

  # Si quien entra cuida a este joven: es consejero de su compañía, o auxiliar o consejero asistente de su rama
  # (Participant#care_company_ids). El tablero lo pregunta por cada tarjeta, así que las compañías a su cargo se
  # buscan una vez por página.
  def infirmary_care_team?(joven)
    return false if joven&.company_id.nil?

    @infirmary_care_company_ids ||= begin
      actor = Current.user&.participant
      actor&.care_company_ids || []
    end
    @infirmary_care_company_ids.include?(joven.company_id)
  end
  private :infirmary_care_team?

  # Finanzas ------------------------------------------------------------------
  def can_view_finances?
    Current.user&.finance_viewer? || false
  end

  def can_operate_finances?
    Current.user&.finance_operator? || false
  end

  def can_approve_expenses?
    Current.user&.expense_approver? || false
  end

  def can_configure_finances?
    Current.user&.finance_configurator? || false
  end

  def can_handle_account_of?(participant)
    return false if participant.practice? || !can_manage_accounts?

    full_company_access? || !(participant.director? || participant.coordinador?)
  end
  private :can_handle_account_of?

  # Inventario ------------------------------------------------------------------
  # Cualquier miembro de logística ve y ajusta existencias; crear o borrar un inventario entero
  # queda para el acceso total y el director de logística.
  def can_view_inventory?
    Current.user&.inventory_member? || false
  end

  def can_adjust_inventory?
    can_view_inventory?
  end

  def can_manage_inventories?
    full_company_access? || Current.user&.participant&.director_logistica? || false
  end

  # Reportes -------------------------------------------------------------------
  # El acceso total imprime todo; el director de logística entra solo a lo suyo (inventario y gastos).
  def can_view_reports?
    Current.user&.reports_viewer? || false
  end

  def can_view_participant_reports?
    full_company_access?
  end

  def can_view_logistics_reports?
    full_company_access? || Current.user&.participant&.director_logistica? || false
  end

  # La carga masiva: acceso total y el director de logística (el registro ya no: crea fichas de a una).
  def can_import_participants?
    full_company_access? || Current.user&.participant&.director_logistica? || false
  end

  # Compañías y consejeros por archivo: arman el personal de las compañías, que es de acceso total.
  def can_import_staffing?
    full_company_access?
  end

  def can_manage_alerts?
    Current.user&.alert_manager? || false
  end

  def can_manage_agenda?
    Current.user&.agenda_manager? || false
  end

  # Assignments follow the chain of command: the director couple and the coordinators reach everybody, a
  # coordinador auxiliar everybody below them (anyone but direction, coordination and the logistics directors,
  # ABOVE_AUXILIAR) and so does a consejero asistente, a consejero their own company, and the logistics
  # director their own team.
  ABOVE_AUXILIAR = %w[director coordinador director_logistica].freeze
  def can_assign_to?(participant)
    return false if Current.user.nil? || participant.nil? || participant.practice?
    return true if full_company_access?

    actor = Current.user.participant
    return false if actor.nil?

    case actor.rol.to_s
    when "director_logistica"
      participant.logistica? || participant.director_logistica?
    when "auxiliar", "consejero_asistente"
      # El coordinador auxiliar y el consejero asistente: a todo el evento, menos a quienes están por encima.
      ABOVE_AUXILIAR.exclude?(participant.rol.to_s)
    when "consejero"
      actor.counselor_scope.map(&:id).include?(participant.company_id)
    else
      false
    end
  end

  private
    # Contacto, salud y acomodación: lo que un líder necesita para cuidar a su gente.
    CARE_ATTRIBUTES = %i[avatar room shirt_number phone_number email_address emergency_contact_number
                         emergency_contact_name emergency_contact_relation emergency_contact_email
                         emergency_contact_2_number emergency_contact_2_name emergency_contact_2_relation
                         emergency_contact_2_email medical_information emotional_information diet
                         additional_medical_notes additional_instructions].freeze

    # Quién es la persona y dónde encaja en el evento.
    IDENTITY_ATTRIBUTES = %i[first_name last_name preferred_name birth_date age m_person_in_charge h_person_in_charge
                             identity_document gender stake ward other_stake other_ward bishop_name bishop_email
                             rol company_id logistics_area_id].freeze

    # Una encuesta la maneja (edita, abre, cierra, ve resultados) acceso total, o el director de logística si es suya.
    def can_manage_survey?(survey)
      user = Current.user
      return false unless user&.survey_manager?
      return true if user.full_access?

      survey.created_by_id.present? && survey.created_by_id == user.participant&.id
    end

    def require_survey_manager!
      deny_unless(Current.user&.survey_manager?, surveys_path, "Las encuestas las hacen la dirección y el director de logística")
    end

    # El filtro de casi todos los require_…!: sin permiso, de vuelta a una página que sí puede abrir, con el porqué.
    def deny_unless(allowed, fallback, message)
      redirect_to fallback, alert: message unless allowed
    end

    def require_finance_viewer!
      deny_unless(can_view_finances?, dashboard_path, "Finanzas es del área de Finanzas y la dirección")
    end

    def require_finance_operator!
      deny_unless(can_operate_finances?, finances_path, "Solo el área de Finanzas y el director de logística mueven gastos")
    end

    def require_expense_approver!
      deny_unless(can_approve_expenses?, finances_path, "Los gastos los aprueban el matrimonio director y el director de logística")
    end

    def require_finance_configurator!
      deny_unless(can_configure_finances?, finances_path, "El presupuesto lo definen el director de logística y la dirección")
    end

    def require_rooms_viewer!
      deny_unless(can_view_rooms?, dashboard_path, "Los cuartos son solo para el staff")
    end

    def require_rooms_manager!
      deny_unless(can_manage_rooms?, rooms_path, "Los cuartos los ordenan la dirección y el director de logística")
    end

    def require_infirmary_viewer!
      deny_unless(can_view_infirmary?, dashboard_path, "Enfermería es solo para el staff")
    end

    def require_infirmary_operator!
      deny_unless(can_operate_infirmary?, infirmary_visits_path, "Solo enfermería y la dirección ingresan, dan de alta y escriben la ficha clínica")
    end

    def require_logistics_areas_access!
      deny_unless(can_manage_logistics_areas?, dashboard_path, "Las áreas de logística las administra el director de logística")
    end

    def require_checkin_access!
      deny_unless(can_check_in?, dashboard_path, "El registro de llegadas es del comité de registro")
    end

    def require_inventory_access!
      deny_unless(can_view_inventory?, dashboard_path, "No estás autorizado para ver el inventario")
    end

    def require_inventory_management!
      deny_unless(can_manage_inventories?, inventories_path, "Solo la dirección de logística puede crear o cambiar inventarios")
    end

    def require_reports_access!
      deny_unless(can_view_reports?, dashboard_path, "No estás autorizado para ver los reportes")
    end

    def require_logistics_reports!
      deny_unless(can_view_logistics_reports?, reports_path, "No estás autorizado para ver este reporte")
    end

    def require_participant_reports!
      deny_unless(can_view_participant_reports?, reports_path, "No estás autorizado para ver este reporte")
    end

    def require_participant_import!
      deny_unless(can_import_participants?, dashboard_path, "No estás autorizado para cargar participantes")
    end

    def require_participant_create!
      deny_unless(can_create_participants?, dashboard_path, "No estás autorizado para registrar participantes")
    end

    def require_participant_edit!
      deny_unless(can_edit_participant?(@participant), participants_path, "No estás autorizado para editar este registro")
    end

    def require_participant_delete!
      deny_unless(can_delete_participant?(@participant), participants_path, "No estás autorizado para borrar registros")
    end

    def require_agenda_manager!
      deny_unless(can_manage_agenda?, agenda_path, "No estás autorizado para editar la agenda")
    end

    def require_alert_manager!
      deny_unless(can_manage_alerts?, notifications_path, "No estás autorizado para enviar alertas")
    end

    def require_staff_manager!
      deny_unless(Current.user&.admin_or_staff_manager?, dashboard_path, "Acceso no autorizado")
    end

    def require_full_company_access!
      deny_unless(full_company_access?, companies_path, "No estás autorizado para realizar esta acción")
    end

    def require_company_edit!
      editable = if @auxiliar_company
        can_edit_auxiliar_company?(@auxiliar_company)
      else
        can_edit_company?(@company)
      end
      unless editable
        redirect_to(@auxiliar_company || @company || companies_path, alert: "No estás autorizado para editar esta compañía")
      end
    end

    # Asignar o quitar líderes es más que editar datos: el consejero no toca su propia plantilla.
    def require_company_staffing!
      staffing = if @auxiliar_company
        can_edit_auxiliar_company_staffing?(@auxiliar_company)
      else
        can_edit_company_staffing?(@company)
      end
      unless staffing
        redirect_to(@auxiliar_company || @company || companies_path, alert: "No estás autorizado para cambiar los líderes de esta compañía")
      end
    end

    # Qué campos puede tocar el actor en esta ficha; sobre cuáles fichas manda lo decide can_edit_participant?.
    def allowed_participant_attributes(target = nil)
      return [] if Current.user.nil?

      actor = Current.user.participant
      attributes = if full_company_access? || Current.user.checkin_member? || actor&.director_logistica?
        CARE_ATTRIBUTES + IDENTITY_ATTRIBUTES
      elsif actor&.auxiliar? || actor&.consejero? || actor&.consejero_asistente? || editing_self?(actor, target)
        CARE_ATTRIBUTES
      else
        []
      end

      # Nadie se asciende a sí mismo: el rol, la compañía y el área las cambia quien tiene acceso total.
      attributes -= %i[rol company_id logistics_area_id] if editing_self?(actor, target) && !full_company_access?
      attributes -= %i[emotional_information] unless can_read_emotional_information?(target)
      attributes
    end

    def editing_self?(actor, target)
      actor.present? && target.present? && actor.id == target.id
    end
end
