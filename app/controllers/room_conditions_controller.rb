class RoomConditionsController < ApplicationController
  before_action :require_rooms_manager!

  def index
    @condition = new_condition(params[:tipo])
    load_list
  end

  def create
    @condition = RoomCondition.new(condition_params.merge(created_by_name: Current.user.participant&.full_name || "Administrador del sistema"))
    if @condition.valid?
      @warnings = RoomConditionConflicts.new(@condition, show_special: Current.user.superadmin?).warnings
      if @warnings.empty? || params[:confirmar] == "1"
        @condition.save!
        record_audit!(category: :cuartos, action: "created", target: nil,
                      summary: "Agregó la regla de ordenamiento n.º #{@condition.number}: #{@condition.sentence}")
        return redirect_to room_conditions_path, notice: "Regla n.º #{@condition.number} agregada: se aplica la próxima vez que se ordenen los cuartos."
      end
    end

    load_list
    render :index, status: :unprocessable_entity
  end

  def update
    condition = RoomCondition.find(params[:id])
    condition.update!(active: params[:activa] == "1")
    record_audit!(category: :cuartos, action: "updated", target: nil,
                  summary: "#{condition.active? ? "Reactivó" : "Pausó"} la regla de ordenamiento n.º #{condition.number}: #{condition.sentence}")
    redirect_to room_conditions_path, status: :see_other,
                notice: condition.active? ? "Regla n.º #{condition.number} activa otra vez." : "Regla n.º #{condition.number} en pausa: «Ordenar cuartos» no la toma en cuenta."
  end

  def destroy
    condition = RoomCondition.find(params[:id])
    condition.destroy!
    record_audit!(category: :cuartos, action: "destroyed", target: nil,
                  summary: "Borró la regla de ordenamiento n.º #{condition.number}: #{condition.sentence}")
    redirect_to room_conditions_path, notice: "Regla n.º #{condition.number} borrada.", status: :see_other
  end

  private
    def condition_params
      params.expect(room_condition: [ :kind, :strength, :negated,
                                      who: [ [ :field, :op, :value, :value2, values: [] ] ],
                                      place: [ [ :field, :op, :value, :value2, values: [] ] ],
                                      settings: [ :field, :max, :scope, roles: [] ] ])
    end

    def new_condition(kind)
      kind = RoomCondition.kinds.key?(kind) ? kind : "lugar"
      RoomCondition.new(kind: kind, who: [ RoomCondition::JOVENES_LINE ],
                        place: kind == "lugar" ? [ { "field" => "pasillo", "op" => "es_uno_de", "values" => [] } ] : [],
                        settings: kind == "grupo" ? { "field" => "barrio", "max" => "2" } : { "scope" => "cuarto" })
    end

    def load_list
      @conditions = RoomCondition.ordered.to_a
      return if @conditions.empty?

      people = RoomPlanner.people
      hallways = Hallway.ordered.includes(:rooms).to_a
      @current = RoomConditionEvaluator.current(@conditions.select(&:active?)).index_by { |result| result.condition.id }
      enabled = @conditions.select(&:active?)
      @list_warnings = enabled.to_h do |condition|
        [ condition.id, RoomConditionConflicts.new(condition, others: enabled, people: people, hallways: hallways,
                                                   show_special: Current.user.superadmin?).warnings ]
      end
    end
end
