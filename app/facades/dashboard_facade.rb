class DashboardFacade
  GLOBAL_STATS_TTL = 30.seconds

  # Memoria del proceso y no Rails.cache: en producción esa caché es Postgres, una ida y vuelta por cifra.
  def self.global_cache
    @global_cache ||= if Rails.cache.is_a?(ActiveSupport::Cache::NullStore)
      Rails.cache
    else
      ActiveSupport::Cache::MemoryStore.new(size: 4.megabytes)
    end
  end

  def initialize(user: nil, night_lists: nil)
    @user = user
    @night_lists = night_lists
  end

  def total_participants
    @total_participants ||= global(:total_participants) { Participant.count }
  end

  def participants_by_age
    @participants_by_age ||= global(:participants_by_age) { Participant.jovenes.data_by_age }
  end

  def total_jovenes
    @total_jovenes ||= global(:total_jovenes) { Participant.jovenes_count }
  end

  def total_staff
    @total_staff ||= global(:total_staff) { Participant.staff_count }
  end

  def count_by_stake
    @count_by_stake ||= global(:count_by_stake) { Participant.jovenes.stake_count }
  end

  def count_by_role
    @count_by_role ||= global(:count_by_role) { Participant.role_count }
  end

  def male_count
    @male_count ||= global(:male_count) { Participant.jovenes.male_count }
  end

  def female_count
    @female_count ||= global(:female_count) { Participant.jovenes.female_count }
  end

  def shirt_count
    @shirt_count ||= global(:shirt_count) { Participant.shirt_count }
  end

  def special_care
    @special_care ||= global(:special_care) do
      {
        medical_information: Participant.jovenes.with_medical_note(:medical_information).count,
        diet: Participant.jovenes.with_medical_note(:diet).count
      }
    end
  end

  def jovenes_by_dining_hall
    @jovenes_by_dining_hall ||= global(:jovenes_by_dining_hall) { Company.jovenes_by_dining_hall }
  end

  def event_readiness(fresh: false)
    @event_readiness ||= fresh ? build_event_readiness : global(:event_readiness) { build_event_readiness }
  end

  def build_event_readiness
    jovenes = Participant.jovenes
    staff = Participant.staff
    counselors = Membership.consejero.where(associable_type: "Company").pluck(:associable_id, :gender)
                           .group_by(&:first).transform_values { |rows| rows.map(&:last) }
    companies = Company.order(:number).pluck(:id)
    missing = ->(gender) { companies.reject { |id| counselors.fetch(id, []).include?(Participant.genders[gender]) } }

    {
      jovenes: %w[sin_compania sin_cuarto no_asistira].map { |key| [ key, jovenes.by_pending(key).count ] },
      fichas: %w[sin_emergencia sin_nacimiento sin_talla sin_documentos sin_asistencia].map { |key| [ key, jovenes.by_pending(key).count ] },
      staff: %w[sin_cuenta sin_entrar].map { |key| [ key, staff.by_pending(key).count ] },
      companies: { "H" => missing.("H"), "M" => missing.("M") },
      companies_total: companies.size
    }
  end
  private :build_event_readiness

  def next_activities(limit = 2)
    @next_activities ||= Activity.visible_to(@user&.participant).where(starts_at: Time.current..).order(:starts_at).limit(limit).to_a
  end

  def activity_now
    return @activity_now if defined?(@activity_now)

    now = Time.current
    @activity_now = Activity.visible_to(@user&.participant).where(starts_at: ..now).where("ends_at > ?", now).order(:starts_at).last
  end

  BIRTHDAYS_SHOWN = 6

  def birthdays_today(today = Date.current)
    @birthdays_today ||= begin
      scope = birthday_scope
      if scope
        days = [ today.day ]
        days << 29 if today.month == 2 && today.day == 28 && !today.leap?
        scope.where("EXTRACT(MONTH FROM participants.birth_date) = ?", today.month)
             .where("EXTRACT(DAY FROM participants.birth_date) IN (?)", days)
             .includes(:company, Participant::AVATAR_PRELOAD)
             .order(:first_name, :last_name).to_a
      else
        []
      end
    end
  end

  # Trae información emocional: solo para el consejero, que ya la lee en la ficha de sus jóvenes.
  def special_needs
    @special_needs ||= if @user&.participant&.consejero? && !@user.jovenes_hidden?
      counselor_jovenes.coming.includes(Participant::AVATAR_PRELOAD).order(:first_name, :last_name)
                       .filter_map { |joven| (needs = joven.care_needs).any? && [ joven, needs ] }
                       .partition { |_, needs| needs != [ :dieta ] }
    else
      [ [], [] ]
    end
  end

  RECENT_NOTICES = 2
  NOTICES_WINDOW = 24.hours

  def recent_notices
    @recent_notices ||= if @user&.participant&.consejero?
      Alert.inbox_for(@user).where(source: %i[manual agenda]).where(created_at: NOTICES_WINDOW.ago..)
           .recent.limit(RECENT_NOTICES).to_a
    else
      []
    end
  end

  def simple_kpis
    @simple_kpis ||= case @user&.participant&.rol
    when "consejero" then company_kpis(counselor_jovenes, "Mis jóvenes", :my_company)
    when "auxiliar", "consejero_asistente" then company_kpis(auxiliar_jovenes, "Jóvenes a cargo", :my_company)
    when "coordinador" then company_kpis(Participant.jovenes, "Jóvenes", :participants)
    when "director_logistica" then logistics_director_kpis
    when "logistica" then logistics_kpis
    else direction_kpis
    end
  end

  private
    def global(name, &block)
      self.class.global_cache.fetch([ "dashboard-global", name ], expires_in: GLOBAL_STATS_TTL, &block)
    end

    def kpi(label, value, icon, tone, sub: nil, badge: nil, link: nil)
      { label: label, value: value, sub: sub, badge: badge, icon: icon, tone: tone, link: link }
    end

    def birthday_scope
      return if @user.nil?
      return Participant.all if @user.full_access_by_role?
      return if @user.jovenes_hidden?

      case @user.participant&.rol
      when "consejero" then counselor_jovenes
      when "auxiliar", "consejero_asistente" then auxiliar_jovenes
      end
    end

    def counselor_jovenes
      Participant.jovenes.where(company_id: @user.participant.counselor_scope.select(:id))
    end

    def auxiliar_jovenes
      Participant.jovenes.where(company_id: @user.participant.auxiliar_scope[:companies].map(&:id))
    end

    def company_kpis(jovenes, label, link)
      present, night = night_attendance_present(jovenes)
      visits = InfirmaryVisit.ongoing.where(participant_id: jovenes.select(:id)).group(:status).count
      on_the_way = visits.fetch("en_camino", 0)
      [
        kpi(label, jovenes.count, "users", :green, link: link),
        kpi("Enfermería", visits.values.sum, "heart-pulse", :rose,
            sub: ("#{on_the_way} en camino" if on_the_way.positive?), badge: "Ahora", link: :infirmary),
        @night_lists.present? ? tonight_kpi : kpi("Conteo", present || "—", "moon-star", :indigo,
            sub: present ? "de #{jovenes.count} · #{night}" : "Sin pasar", link: :night_attendance)
      ]
    end

    def tonight_kpi
      sent = NightAttendance.where(night_on: NightAttendance.current_night,
                                   company_id: @night_lists.map { |company, _| company.id }).includes(:marks)
                            .select { |attendance| @night_lists.any? { |company, gender| company.id == attendance.company_id && gender == attendance.gender } }
      total = @night_lists.size
      if sent.size == total
        absent = sent.sum { |attendance| attendance.marks.count(&:ausente?) }
        time = sent.map(&:confirmed_at).max.strftime("%H:%M")
        kpi("Conteo", "Enviado", "circle-check", :green, sub: absent.zero? ? "Sin ausentes" : "#{absent} #{absent == 1 ? "ausente" : "ausentes"}",
            badge: time, link: :my_night_list)
      else
        kpi("Conteo", "Pendiente", "moon-star", :amber,
            sub: total > 1 ? "#{sent.size} de #{total} listas" : "Esta noche", badge: "Hoy", link: :my_night_list)
      end
    end

    def night_attendance_present(jovenes)
      now = Time.current
      night = NightAttendance.current_night(now)
      night -= 1 if now.hour.between?(NightAttendance::NIGHT_ENDS_AT, 17)
      marks = NightAttendanceMark.joins(:night_attendance).where(night_attendances: { night_on: night }, participant_id: jovenes.select(:id))
      return [ nil, nil ] unless marks.exists?

      [ marks.presente.count, night == NightAttendance.current_night(now) ? "esta noche" : "anoche" ]
    end

    def direction_kpis
      [
        kpi("Jóvenes", total_jovenes, "users", :green, link: :participants),
        kpi("Staff", total_staff, "user-star", :amber, link: :staff),
        kpi("Enfermería", InfirmaryVisit.outside_reserve.adentro.count, "heart-pulse", :rose, badge: "Ahora", link: :infirmary)
      ]
    end

    def logistics_director_kpis
      [
        kpi("Mi comité", Participant.where(rol: %w[logistica director_logistica]).count, "users", :teal, link: :logistics_areas),
        arrivals_kpi,
        kpi("Por reponer", InventoryItem.low.count, "package", :amber, sub: "Inventario", link: :inventories)
      ]
    end

    def logistics_kpis
      area = @user.participant.logistics_area
      team = kpi("Mi equipo", area ? area.members.count : 1, "users", :teal, sub: area&.name)
      if area&.checkin?
        arrived = arrived_jovenes
        [ arrivals_kpi, kpi("Por llegar", expected_jovenes - arrived, "clock", :amber, link: :checkins), team ]
      elsif area&.nursing?
        [
          kpi("Adentro", InfirmaryVisit.outside_reserve.adentro.count, "heart-pulse", :rose, badge: "Ahora", link: :infirmary),
          kpi("En camino", InfirmaryVisit.outside_reserve.en_camino.count, "footprints", :amber, link: :infirmary),
          kpi("Atendidos", InfirmaryVisit.outside_reserve.admitted_on(Date.current).count, "clipboard-check", :green, badge: "Hoy", link: :infirmary)
        ]
      elsif area&.finance?
        [
          kpi("Por aprobar", Expense.presented.count, "wallet", :amber, sub: "Gastos", link: :finances),
          kpi("Por consolidar", Expense.approved.count, "receipt", :indigo, sub: "Sin factura", link: :finances),
          team
        ]
      else
        [ team, kpi("Jóvenes", total_jovenes, "user", :green, link: :participants), kpi("Staff", total_staff, "user-star", :amber, link: :staff) ]
      end
    end

    def arrivals_kpi
      kpi("Llegaron", arrived_jovenes, "scan-line", :blue, sub: "de #{expected_jovenes}", link: :checkins)
    end

    def expected_jovenes
      @expected_jovenes ||= global(:expected_jovenes) { Participant.jovenes.coming.count }
    end

    def arrived_jovenes
      @arrived_jovenes ||= Checkin.joins(:participant).merge(Participant.jovenes).count
    end
end
