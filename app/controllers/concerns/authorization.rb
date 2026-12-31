module Authorization
  extend ActiveSupport::Concern

  included do
    helper_method :can_view_companies?, :can_edit_diet?, :full_company_access?, :can_edit_auxiliar_company?, :can_edit_company?,
                  :can_edit_company_staffing?, :can_edit_auxiliar_company_staffing?, :company_edit_level,
                  :auxiliar_company_edit_level,
                  :can_manage_staff?, :can_manage_alerts?, :can_manage_agenda?, :can_assign_to?,
                  :can_edit_participant?, :can_create_participants?, :can_delete_participant?, :can_edit_full_profile?,
                  :can_view_reports?, :can_view_participant_reports?, :can_view_logistics_reports?, :can_import_participants?,
                  :can_view_inventory?, :can_adjust_inventory?, :can_manage_inventories?, :can_check_in?, :can_manage_logistics_areas?,
                  :can_view_finances?, :can_operate_finances?, :can_approve_expenses?, :can_configure_finances?,
                  :can_manage_accounts?, :can_create_account_for?, :can_reset_account_of?,
                  :can_view_night_attendance?, :can_view_general_night_attendance?, :night_attendance_gender_for, :can_open_night_attendance?,
                  :can_take_night_attendance?, :own_night_attendance_lists, :can_take_headcount?,
                  :can_view_infirmary?, :can_operate_infirmary?, :can_announce_infirmary?, :can_read_infirmary_notes?,
                  :can_cancel_infirmary_visit?, :can_read_emotional_information?, :can_filter_emotional_information?,
                  :can_import_staffing?, :can_view_rooms?, :can_manage_rooms?, :can_manage_bed_holds?, :can_suggest_company?,
                  :can_manage_reserve?, :can_reserve_participant?, :pending_filters, :can_view_event_readiness?,
                  :can_manage_bishop_forms?, :can_view_identity_photo?, :can_edit_identity_photo?
  end

  def can_view_companies?
    Current.user.present?
  end

  def full_company_access?
    Current.user&.full_access? || false
  end

  def can_edit_participant?(participant)
    return false if Current.user.nil? || participant.nil? || participant.practice?
    return true if full_company_access?

    actor = Current.user.participant
    return false if actor.nil?
    return true if actor.id == participant.id
    return true if Current.user.checkin_member? && participant.joven?

    case actor.rol.to_s
    when "director_logistica" then participant.logistica? || participant.director_logistica?
    when "logistica"          then Current.user.checkin_member? && participant.joven?
    when "auxiliar", "consejero_asistente" then participant.joven? && actor.auxiliar_scope[:companies].map(&:id).include?(participant.company_id)
    when "consejero"          then participant.joven? && actor.counselor_scope.map(&:id).include?(participant.company_id)
    else false
    end
  end

  def can_edit_diet?(participant)
    Current.user&.meals_manager? && !participant.practice?
  end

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

  def can_edit_full_profile?(participant)
    allowed_participant_attributes(participant).include?(:rol)
  end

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

  def can_manage_accounts?
    Current.user&.account_manager? || false
  end

  def can_create_account_for?(participant)
    participant.present? && participant.user.nil? && can_handle_account_of?(participant)
  end

  def can_reset_account_of?(participant)
    participant&.user.present? && participant.user != Current.user && can_handle_account_of?(participant)
  end

  def can_manage_logistics_areas?
    Current.user&.logistics_areas_manager? || false
  end

  def can_check_in?
    Current.user&.checkin_registrar? || false
  end

  def can_view_night_attendance?
    Current.user&.night_attendance_viewer? || false
  end

  def can_view_general_night_attendance?
    Current.user&.general_night_attendance_viewer? || false
  end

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
    return true if can_view_general_night_attendance? || night_attendance_gender_for(company).present?

    can_view_night_attendance? && Current.user.participant.care_company_ids.include?(company.id)
  end

  def can_take_night_attendance?(company, gender, night)
    return false unless night == NightAttendance.current_night
    return true if full_company_access?

    night_attendance_gender_for(company) == gender.to_s
  end

  def can_take_headcount?(company)
    full_company_access? || Current.user&.participant&.care_company_ids.to_a.include?(company.id)
  end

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

  def can_suggest_company?
    allowed_participant_attributes(Participant.new(rol: "joven")).include?(:company_id)
  end

  def can_manage_bishop_forms?
    Current.user&.bishop_forms_manager? || false
  end

  def can_view_identity_photo?(participant)
    return false unless Current.user&.identity_photo_viewer? && participant && !participant.practice?
    return true if participant == Current.user.participant

    !(participant.joven? ? Current.user.jovenes_hidden? : Current.user.company_hidden?)
  end

  def can_edit_identity_photo?(participant)
    can_view_identity_photo?(participant) && can_edit_participant?(participant)
  end

  def can_manage_reserve?
    Current.user&.reserve_manager? || false
  end

  def can_reserve_participant?(participant)
    (can_manage_reserve? && participant&.reservable? && participant != Current.user.participant) || false
  end

  def can_view_rooms?
    Current.user&.rooms_viewer? || false
  end

  def can_manage_rooms?
    Current.user&.rooms_manager? || false
  end

  def can_manage_bed_holds?
    Current.user&.superadmin? || false
  end

  def can_view_infirmary?
    Current.user&.infirmary_viewer? || false
  end

  def can_operate_infirmary?
    Current.user&.infirmary_operator? || false
  end

  def can_announce_infirmary?(joven)
    joven&.joven? && infirmary_care_team?(joven) || false
  end

  def can_read_infirmary_notes?(participant)
    return false if Current.user.nil? || participant.nil?
    return true if can_operate_infirmary? || Current.user.participant&.director?

    participant.joven? && infirmary_care_team?(participant)
  end

  def can_read_emotional_information?(participant)
    return false if Current.user.nil?
    return true if can_operate_infirmary? || Current.user.participant&.director?
    return false if participant.nil? || participant.new_record?

    Current.user.participant_id == participant.id || infirmary_care_team?(participant)
  end

  def can_filter_emotional_information?
    Current.user&.full_access? || false
  end

  def pending_filters(staff:)
    return Participant::JOVEN_PENDING_FILTERS unless staff

    can_manage_accounts? || can_view_event_readiness? ? Participant::STAFF_PENDING_FILTERS : {}
  end

  def can_view_event_readiness?
    Current.user&.event_readiness_viewer? || false
  end

  def can_cancel_infirmary_visit?(visit)
    return false unless visit&.en_camino?

    can_operate_infirmary? || (visit.announced_by_id.present? && visit.announced_by_id == Current.user&.participant_id)
  end

  def infirmary_care_team?(joven)
    return false if joven&.company_id.nil?

    @infirmary_care_company_ids ||= begin
      actor = Current.user&.participant
      actor&.care_company_ids || []
    end
    @infirmary_care_company_ids.include?(joven.company_id)
  end
  private :infirmary_care_team?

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

    return true if full_company_access?
    return false if participant.director? || participant.coordinador? || participant.user&.full_access?

    !Current.user.granted?(:cuentas) || !(participant.director_logistica? || participant.user&.access_grants.present?)
  end
  private :can_handle_account_of?

  def can_view_inventory?
    Current.user&.inventory_member? || false
  end

  def can_adjust_inventory?
    can_view_inventory?
  end

  def can_manage_inventories?
    Current.user&.inventory_manager? || false
  end

  def can_view_reports?
    Current.user&.reports_viewer? || false
  end

  def can_view_participant_reports?
    Current.user&.participant_reports_viewer? || false
  end

  def can_view_logistics_reports?
    can_view_participant_reports? || Current.user&.participant&.director_logistica? || false
  end

  def can_import_participants?
    Current.user&.participant_importer? || false
  end

  def can_import_staffing?
    full_company_access?
  end

  def can_manage_alerts?
    Current.user&.alert_manager? || false
  end

  def can_manage_agenda?
    Current.user&.agenda_manager? || false
  end

  ABOVE_AUXILIAR = %w[director coordinador director_logistica].freeze
  def can_assign_to?(participant)
    return false if Current.user.nil? || participant.nil? || participant.practice?
    return true if full_company_access?
    return true if Current.user.granted?(:asignaciones) && ABOVE_AUXILIAR.exclude?(participant.rol.to_s)

    actor = Current.user.participant
    return false if actor.nil?

    case actor.rol.to_s
    when "director_logistica"
      participant.logistica? || participant.director_logistica?
    when "auxiliar", "consejero_asistente"
      ABOVE_AUXILIAR.exclude?(participant.rol.to_s)
    when "consejero"
      actor.counselor_scope.map(&:id).include?(participant.company_id)
    else
      false
    end
  end

  private
    CARE_ATTRIBUTES = %i[avatar room shirt_number phone_number email_address emergency_contact_number
                         emergency_contact_name emergency_contact_relation emergency_contact_email
                         emergency_contact_2_number emergency_contact_2_name emergency_contact_2_relation
                         emergency_contact_2_email medical_information emotional_information diet
                         additional_medical_notes additional_instructions].freeze

    IDENTITY_ATTRIBUTES = %i[first_name last_name preferred_name birth_date age m_person_in_charge h_person_in_charge
                             identity_document gender stake ward other_stake other_ward bishop_name bishop_email
                             rol company_id logistics_area_id].freeze

    def require_registration_links_manager!
      deny_unless(Current.user&.registration_links_manager?, dashboard_path, "No estás autorizado para ver los enlaces de autorregistro")
    end

    def require_self_registrations_reviewer!
      deny_unless(Current.user&.self_registrations_reviewer?, dashboard_path, "Revisar el autorregistro es de la dirección, la coordinación y registro")
    end

    def require_bishop_forms_manager!
      deny_unless(can_manage_bishop_forms?, dashboard_path, "No estás autorizado para ver los documentos de los obispos")
    end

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

    def require_audit_log_viewer!
      deny_unless(Current.user&.audit_log_viewer?, dashboard_path, "Acceso no autorizado")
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

    def allowed_participant_attributes(target = nil)
      return [] if Current.user.nil?

      actor = Current.user.participant
      attributes = if full_company_access? || Current.user.checkin_member? || actor&.director_logistica? || reviewing_registration?(target)
        CARE_ATTRIBUTES + IDENTITY_ATTRIBUTES
      elsif actor&.auxiliar? || actor&.consejero? || actor&.consejero_asistente? || editing_self?(actor, target)
        CARE_ATTRIBUTES
      else
        []
      end

      attributes -= %i[rol company_id logistics_area_id] if editing_self?(actor, target) && !full_company_access?
      attributes -= %i[emotional_information] unless can_read_emotional_information?(target)
      attributes += %i[auxiliar_company_id] if full_company_access? && target.nil?
      attributes
    end

    def reviewing_registration?(target)
      Current.user.self_registrations_reviewer? && (target.nil? || target.new_record?)
    end

    def editing_self?(actor, target)
      actor.present? && target.present? && actor.id == target.id
    end
end
