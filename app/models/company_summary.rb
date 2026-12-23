class CompanySummary
  Stake = Struct.new(:name, :count, :wards, keyword_init: true)

  attr_reader :company

  def initialize(company)
    @company = company
    @jovenes = company.participants.select(:id, :gender, :stake, :ward, :other_stake, :other_ward).to_a
  end

  def total
    @jovenes.size
  end

  def women
    @jovenes.count { |joven| joven.gender == "M" }
  end

  def men
    @jovenes.count { |joven| joven.gender == "H" }
  end

  def stakes
    @stakes ||= @jovenes.group_by { |joven| stake_label(joven) }.map { |name, jovenes|
      wards = jovenes.group_by { |joven| joven.ward_name || "Sin barrio" }.transform_values(&:size)
                     .sort_by { |ward, count| [ -count, ward ] }.to_h
      Stake.new(name: name, count: jovenes.size, wards: wards)
    }.sort_by { |stake| [ -stake.count, stake.name ] }
  end

  def wards_count
    stakes.sum { |stake| stake.wards.size }
  end

  private
    def stake_label(joven)
      Participant::STAKE_LABELS[joven.stake] || joven.other_stake.presence || "Sin estaca"
    end
end
