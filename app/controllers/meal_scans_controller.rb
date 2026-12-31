class MealScansController < ApplicationController
  before_action :require_meals_manager!
  include MealDesk

  def roster
    people = @meal.people
    people = people.staff if jovenes_hidden_here? && Meal.trial?
    people = helpers.preload_thumbs(people.includes(:company, :companies, :logistics_area).order(:first_name, :last_name).to_a)
    in_infirmary = InfirmaryVisit.outside_reserve.ongoing.where.not(admitted_at: nil).pluck(:participant_id).to_set

    render json: { people: people.map { |person| card(person).merge(infirmary: in_infirmary.include?(person.id)) }, **state }
  end

  private
    def station = "food"
    def meal_page = meal_path(@activity)
    def audit_name = nil

    def require_meals_manager!
      return if Current.user.meals_manager?

      respond_to do |format|
        format.html { redirect_to dashboard_path, alert: "Las comidas las maneja Alimentación." }
        format.any { head :forbidden }
      end
    end

    def card(person)
      company = MealDiets.company(person)
      { id: person.id, name: person.full_name, code: person.code, photo: helpers.participant_thumb_url(person),
        company: (company&.name unless company_hidden_here?) || person.logistics_area&.name || person.role_label,
        hall: company&.dining_hall, diet: diet_of(person) }
    end
end
