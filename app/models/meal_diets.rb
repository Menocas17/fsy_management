class MealDiets
  Row = Data.define(:participant, :hall, :group)

  def initialize(jovenes: true, companies: true)
    @jovenes = jovenes
    @companies = companies
  end

  def rows
    @rows ||= people.map { |person| Row.new(participant: person, hall: self.class.hall(person), group: group(person)) }
  end

  def by_hall
    halls = Company::DINING_HALL_LABELS.values
    rows.group_by(&:hall).sort_by { |hall, _| halls.index(hall) || halls.size }
  end

  def self.company(person) = person.company || person.companies.first
  def self.hall(person) = Company::DINING_HALL_LABELS[company(person)&.dining_hall]

  private
    def people
      scope = @jovenes ? Participant.coming : Participant.staff
      scope.with_medical_note("diet").includes(:company, :companies, :logistics_area).order(:first_name, :last_name)
    end

    def group(person)
      company = self.class.company(person)
      return person.logistics_area&.name || person.role_label unless company

      @companies ? company.name : person.role_label
    end
end
