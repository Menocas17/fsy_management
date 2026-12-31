class Hotel::MealScansController < Hotel::BaseController
  include MealDesk

  # El hotel no ve nombres ni fotos: solo el código del gafete y la dieta que tiene que servir.
  def roster
    people = @meal.people.select(:id, :code, :medical_info).order(:id)
    render json: { people: people.map { |person| { id: person.id, name: person.code, code: person.code, diet: diet_of(person) } }, **state }
  end

  private
    def station = "hotel"
    def meal_page = hotel_meal_path(@activity)
    def audit_name = "#{Current.user.full_name} (hotel)"

    def state
      super.merge(passed: @meal.counted_servings.by_food.where.not(participant_id: nil).distinct.pluck(:participant_id))
    end
end
