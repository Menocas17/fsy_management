class StaffPlacementSuggester
  Reason = CompanySuggester::Reason
  Suggestion = CompanySuggester::Suggestion

  ROLES = %w[consejero auxiliar consejero_asistente].freeze
  SAME_WARD = 10
  PARTNER_WARD = 40
  NOBODY_YET = 3

  def initialize(rol:, gender:, ward: nil)
    @rol = rol.to_s
    @gender = gender.presence
    @ward = ward.presence
  end

  def branch?
    Membership::BRANCH_ROLES.include?(@rol)
  end

  def call(limit: 3)
    return [] unless ROLES.include?(@rol) && @gender

    (branch? ? branch_suggestions : company_suggestions)
      .sort_by { |suggestion| [ suggestion.score, suggestion.company.try(:number) || 0, suggestion.company.name.to_s ] }
      .first(limit)
  end

  private
    def company_suggestions
      staff = Membership.where(associable_type: "Company", role: :consejero).includes(:participant).group_by(&:associable_id)
      wards = jovenes_by_ward(:company_id)
      Company.by_number.filter_map do |company|
        suggest(company, staff.fetch(company.id, []), wards.fetch(company.id, {}), "consejera", "consejero")
      end
    end

    def branch_suggestions
      staff = Membership.where(associable_type: "AuxiliarCompany", role: @rol).includes(:participant).group_by(&:associable_id)
      branches = Company.where.not(auxiliar_company_id: nil).pluck(:id, :auxiliar_company_id).to_h
      wards = Hash.new { |hash, key| hash[key] = Hash.new(0) }
      jovenes_by_ward(:company_id).each do |company_id, counts|
        counts.each { |ward, count| wards[branches[company_id]][ward] += count } if branches[company_id]
      end
      label = Participant.role_label(@rol).downcase
      AuxiliarCompany.order(:name).filter_map do |branch|
        suggest(branch, staff.fetch(branch.id, []), wards.fetch(branch.id, {}), "#{label} mujer", "#{label} hombre")
      end
    end

    def suggest(place, memberships, wards, woman, man)
      people = memberships.filter_map(&:participant)
      return if people.any? { |person| person.gender == @gender }

      reasons = [ Reason.new(text: "Le falta #{@gender == "M" ? woman : man}", tone: :green) ]
      score = people.empty? ? NOBODY_YET : 0
      if @ward
        peers = wards.fetch(@ward, 0)
        reasons << Reason.new(text: peers.zero? ? "Ningún joven de su barrio" : "#{peers} #{peers == 1 ? "joven" : "jóvenes"} de su barrio",
                              tone: peers.zero? ? :green : :amber)
        score += peers * SAME_WARD
        partner = people.find { |person| person.ward == @ward }
        if partner
          reasons << Reason.new(text: "#{partner.first_name} es de su mismo barrio", tone: :rose)
          score += PARTNER_WARD
        end
      end
      Suggestion.new(company: place, score: score, reasons: reasons, jovenes: wards.values.sum)
    end

    def jovenes_by_ward(key)
      Participant.joven.where.not(key => nil).group(key, :ward).count
                 .each_with_object(Hash.new { |hash, id| hash[id] = Hash.new(0) }) { |((id, ward), count), result| result[id][ward] += count }
    end
end
