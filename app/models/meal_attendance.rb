class MealAttendance
  def people(activity) = total(people_by_role, activity)
  def diets(activity) = total(diets_by_role, activity)

  private
    def people_by_role = @people_by_role ||= Participant.coming.group(:rol).count
    def diets_by_role = @diets_by_role ||= Participant.coming.with_medical_note("diet").group(:rol).count

    def total(counts, activity)
      counts.values_at(*activity.diner_roles).sum(&:to_i)
    end
end
