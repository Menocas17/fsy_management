class RoomRulesController < ApplicationController
  before_action :require_superadmin!

  def index
    @rules = RoomRule.joins(:participant, :other).ordered.includes(:participant, :other)
    @rule = RoomRule.new
    load_people
  end

  def create
    @rule = RoomRule.new(rule_params.merge(created_by_name: Current.user.participant&.full_name || "Administrador del sistema"))
    if @rule.save
      redirect_to room_rules_path, notice: "Regla n.º #{@rule.number} agregada: se aplica la próxima vez que se ordenen los cuartos."
    else
      @rules = RoomRule.joins(:participant, :other).ordered.includes(:participant, :other)
      load_people
      render :index, status: :unprocessable_entity
    end
  end

  def destroy
    rule = RoomRule.find(params[:id])
    rule.destroy!
    redirect_to room_rules_path, notice: "Regla n.º #{rule.number} borrada.", status: :see_other
  end

  private
    def require_superadmin!
      raise ActionController::RoutingError, "Not Found" unless Current.user&.superadmin?
    end

    def rule_params
      params.expect(room_rule: %i[participant_id kind other_id note])
    end

    def load_people
      @people = Participant.where.not(gender: nil).includes(:company).order(:first_name, :last_name).to_a
    end
end
