class DiningHalls
  LOCATION = "comedor".freeze
  RANGE = /\A(\d{1,4})(?:\s*(?:-|–|al?)\s*(\d{1,4}))?\z/i
  Hall = Data.define(:key, :name, :companies, :own) do
    def spot = AgendaPlaces.for(name)
    def place_key = AgendaPlaces.key(name)
  end

  class << self
    def serve?(location)
      AgendaPlaces.key(location) == LOCATION
    end

    def all
      numbers = numbers_by_hall
      Company::DINING_HALL_LABELS.map { |key, name| Hall.new(key: key, name: name, companies: compact(numbers[key]), own: false) }
    end

    def for(user)
      company = user.participant&.company unless user.company_coming_soon?
      return [ all.find { |hall| hall.key == company.dining_hall }.with(own: true) ] if company&.dining_hall

      halls = all
      halls = halls.select { |hall| hall.companies.present? }.presence || halls
      user.hotel? || user.company_hidden? || user.company_coming_soon? ? halls.map { |hall| hall.with(companies: "") } : halls
    end

    def without_hall
      compact(numbers_by_hall[nil])
    end

    def compact(numbers)
      numbers.to_a.sort.slice_when { |a, b| b != a + 1 }
             .map { |run| run.size > 1 ? "#{run.first} a #{run.last}" : run.first.to_s }.join(", ")
    end

    private
      def numbers_by_hall
        Company.where.not(number: nil).pluck(:dining_hall, :number).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      end
  end

  attr_reader :errors

  def initialize(texts)
    @texts = Company::DINING_HALL_LABELS.keys.index_with { |key| texts[key].to_s.squish }
    @errors = []
  end

  def text(key) = @texts[key]

  def save
    ranges = @texts.to_h { |key, text| [ key, parse(key, text) ] }
    return false if errors.any?

    numbers = Company.where.not(number: nil).pluck(:number)
    chosen = ranges.transform_values { |list| numbers.select { |number| list.any? { |range| range.cover?(number) } } }
    repeated = chosen.values.flatten.tally.select { |_, times| times > 1 }.keys
    if repeated.any?
      errors << "En los dos salones: #{self.class.compact(repeated)}. Deja cada compañía en uno solo."
      return false
    end

    @changed = Company.transaction do
      halls = chosen.flat_map { |key, list| list.map { |number| [ number, key ] } }.to_h
      Company.where.not(number: nil).lock.to_a.select { |company| company.dining_hall != halls[company.number] }
             .each { |company| company.update_columns(dining_hall: halls[company.number], updated_at: Time.current) }
    end
    true
  end

  def changed? = @changed.present?

  private
    def parse(key, text)
      text.split(/\s*(?:[,;]|\by\b)\s*/).compact_blank.filter_map do |part|
        first, last = part.match(RANGE)&.captures&.map { |number| number&.to_i }
        last ||= first
        next first..last if first && first <= last

        errors << "No se entiende «#{part}» en #{Company::DINING_HALL_LABELS[key]}. Escríbelo como 1 a 15."
        nil
      end
    end
end
