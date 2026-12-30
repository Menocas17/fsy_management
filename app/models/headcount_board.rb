class HeadcountBoard
  Row = Data.define(:company, :total, :count, :missing) do
    def status
      return :sin_reportar unless count

      missing.any? ? :faltan : :completa
    end
  end

  ORDER = %i[faltan sin_reportar completa].freeze

  def initialize(activity, companies)
    @activity = activity
    @companies = companies.to_a
  end

  def rows
    @rows ||= @companies.filter_map { |company| row(company) }.sort_by { |row| [ ORDER.index(row.status), row.company.number.to_i ] }
  end

  def tally
    @tally ||= rows.map(&:status).tally
  end

  def missing
    rows.sum { |row| row.missing.size }
  end

  private
    def row(company)
      jovenes = jovenes_by_company.fetch(company.id, [])
      return if jovenes.empty?

      count = counts[company.id]
      Row.new(company: company, total: jovenes.size, count: count, missing: jovenes.select { |joven| count&.missing_ids&.include?(joven.id) })
    end

    def jovenes_by_company
      @jovenes_by_company ||= Participant.joven.coming.where(company_id: @companies.map(&:id)).order(:first_name, :last_name).group_by(&:company_id)
    end

    def counts
      @counts ||= Headcount.counted(@activity).where(company_id: @companies.map(&:id)).index_by(&:company_id)
    end
end
