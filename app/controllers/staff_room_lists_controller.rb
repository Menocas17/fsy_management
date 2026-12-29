class StaffRoomListsController < ApplicationController
  before_action :require_superadmin!

  def show
  end

  def create
    return redirect_to(staff_room_list_path, alert: "Elige el Excel para subirlo.") if params[:file].blank?

    @filename = params[:file].original_filename
    @list = build_list(StaffRoomSheet.read(params[:file]))
    render :review
  rescue StaffRoomSheet::UnreadableFile => error
    flash.now[:alert] = error.message
    render :show, status: :unprocessable_entity
  end

  def update
    rows = StaffRoomList.load(params[:filas])
    @filename = params[:archivo].to_s.first(120)
    @reserve = Array(params[:apartar])
    @clear_others = params[:liberar] == "1"
    choices = params.permit(personas: rows.map(&:key))[:personas].to_h
    leaving = nil

    Participant.transaction do
      Room.order(:id).lock.load
      Participant.where.not(rol: :joven).order(:id).lock.load
      @list = build_list(rows, choices)
      problem = problem_with(@list)
      if problem
        flash.now[:alert] = problem
      else
        leaving = @list.apply!(reserve: @reserve, clear_others: @clear_others)
        record_audit!(category: :cuartos, action: "updated", target: nil, summary: summary(leaving))
      end
    end
    return render(:review, status: :unprocessable_entity) if leaving.nil?

    redirect_to rooms_path, status: :see_other, notice: notice(leaving)
  rescue JSON::ParserError
    redirect_to staff_room_list_path, alert: "No se pudo leer la lista. Vuelve a subir el Excel."
  end

  private
    def require_superadmin!
      raise ActionController::RoutingError, "Not Found" unless Current.user&.superadmin?
    end

    def build_list(rows, choices = {})
      StaffRoomList.new(rows, choices: choices, compare_companies: !Current.user.company_hidden?)
    end

    def problem_with(list)
      occupied = @reserve & list.placed.map { |entry| entry.room.number }
      if params[:huella] != list.fingerprint
        "Algo cambió mientras revisabas la lista. Revísala otra vez antes de aplicarla."
      elsif (repeated = list.repeated_choice)
        "#{repeated.problem}: deja solo uno de sus lugares."
      elsif occupied.any?
        "El cuarto #{occupied.first} no se puede apartar: elegiste a alguien para él."
      elsif (@reserve - list.reservable.map(&:number)).any?
        "Ese cuarto ya no se puede apartar. Revisa la lista otra vez."
      elsif list.placed.empty? && list.held.empty? && @reserve.empty?
        "No hay nadie a quien ponerle cuarto todavía."
      end
    end

    def summary(leaving)
      "Cargó los cuartos del staff desde «#{@filename}»: #{results(leaving).to_sentence(two_words_connector: " y ", last_word_connector: " y ")}"
    end

    def notice(leaving)
      waiting = @list.left_out(reserve: @reserve).size
      [ "Listo: #{results(leaving).to_sentence(two_words_connector: " y ", last_word_connector: " y ")}.",
        ("#{helpers.pluralize(waiting, "fila quedó", plural: "filas quedaron")} fuera." if waiting.positive?),
        "Al ordenar, elige «Staff en sus cuartos»." ].compact.join(" ")
    end

    def results(leaving)
      placed = @list.placed
      [ "#{helpers.pluralize(placed.size, "persona")} en #{helpers.pluralize(placed.map(&:room).uniq.size, "cuarto")}",
        ("#{helpers.pluralize(@list.held.size, "lugar apartado", plural: "lugares apartados")} a su nombre" if @list.held.any?),
        ("#{helpers.pluralize(leaving, "persona quedó", plural: "personas quedaron")} sin cuarto" if leaving.positive?),
        ("#{helpers.pluralize(@reserve.size, "cuarto apartado", plural: "cuartos apartados")} para el área" if @reserve.any?) ].compact
    end
end
