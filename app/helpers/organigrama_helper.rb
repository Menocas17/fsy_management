module OrganigramaHelper
  # Versión del organigrama general para su caché, en una consulta: cambia si cambia cualquier ficha (nombres,
  # fotos, cuántos jóvenes tiene cada compañía), quién está en qué compañía, o una compañía o un área.
  def self.version
    ActiveRecord::Base.connection.select_rows(<<~SQL).first.join("/")
      SELECT (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM participants),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM memberships),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM companies),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM auxiliar_companies),
             (SELECT COUNT(*) || '-' || COALESCE(MAX(updated_at)::text, '') FROM logistics_areas)
    SQL
  end

  # Los datos de organigrama/_general, cargados desde la vista (dentro de su bloque de caché) para que una
  # visita con la caché llena no consulte nada de esto. Ambas ramas cuelgan de la pareja de directores; la
  # vista de logística deja solo esa rama, y «arriba» (el consejero con las compañías cerradas) quita las compañías
  # y sus consejeros pero deja la coordinación y las compañías auxiliares (con sus auxiliares y consejeros
  # asistentes). Los consejeros asistentes todavía sin rama cuelgan de coordinación.
  def load_general_organigrama
    @directors = Participant.director.with_attached_avatar.order(:gender, :first_name)
    @jovenes_counts = Participant.jovenes.where.not(company_id: nil).group(:company_id).count
    @show_companies = @view == "todo"
    @show_coordination = @show_companies || @view == "arriba"
    @show_logistics = true

    if @show_coordination
      @coordinators = Participant.coordinador.with_attached_avatar.order(:gender, :first_name)
      companies = @show_companies ? { companies: { counselors: Participant::AVATAR_PRELOAD } } : :companies
      @auxiliar_companies = AuxiliarCompany.in_company_order(AuxiliarCompany.includes({ auxiliars: Participant::AVATAR_PRELOAD },
                                                                                       { assistant_counselors: Participant::AVATAR_PRELOAD }, companies))
      @assistants = Participant.consejero_asistente.where.not(id: Membership.where(associable_type: "AuxiliarCompany", role: :consejero_asistente).select(:participant_id))
                               .with_attached_avatar.order(:gender, :first_name, :last_name)
      @orphan_companies = @show_companies ? Company.where(auxiliar_company_id: nil).includes(counselors: Participant::AVATAR_PRELOAD).by_number : Company.none
    end

    @logistics_directors = Participant.director_logistica.with_attached_avatar.order(:gender, :first_name)
    @logistics = Participant.logistica.includes(:logistics_area).with_attached_avatar.order(:first_name, :last_name)
  end
end
