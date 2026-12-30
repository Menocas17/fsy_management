class DiningHallsController < ApplicationController
  before_action :require_agenda_manager!

  def show
    @halls = DiningHalls.all
    @form = DiningHalls.new(@halls.to_h { |hall| [ hall.key, hall.companies ] })
    @without_hall = DiningHalls.without_hall
  end

  def update
    @form = DiningHalls.new(params.permit(salones: Company::DINING_HALL_LABELS.keys)[:salones] || {})
    if @form.save
      audit_split if @form.changed?
      return redirect_to(dining_halls_path, status: :see_other, notice: "Guardado. Cada quien ve el salón de su compañía.")
    end

    @halls = DiningHalls.all
    @without_hall = DiningHalls.without_hall
    render :show, status: :unprocessable_entity
  end

  private
    def audit_split
      split = DiningHalls.all.map { |hall| "#{hall.name}, #{hall.companies.present? ? "compañías #{hall.companies}" : "ninguna"}" }
      record_audit!(category: :companias, action: "updated", target: nil, summary: "Repartió el comedor: #{split.join("; ")}")
    end
end
