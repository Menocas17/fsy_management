# Buscar en toda la app (GlobalSearch). Cualquiera con sesión puede usarla (ver es de todos); el botón vive
# en la barra inferior del modo simple de quien ve todo el evento (User#global_searcher?).
class SearchesController < ApplicationController
  SUGGESTIONS = 4 # por grupo, en el menú de la barra del escritorio

  # El consejero con las compañías cerradas no busca; al resto, GlobalSearch le quita jóvenes y compañías.
  before_action :require_counselor_company_revealed!

  def show
    @query = params[:q].to_s.squish
    @kind = params[:tipo] if GlobalSearch::KINDS.key?(params[:tipo])
    @search = GlobalSearch.new(@query, user: Current.user)
  end

  # El menú de la barra de búsqueda del escritorio (shared/_top_menu): unos pocos jóvenes y staff que coinciden
  # con lo escrito, y cuántos hay de cada uno. Sin los jóvenes abiertos solo trae staff.
  def suggestions
    @query = params[:q].to_s.squish
    @groups = []
    if @query.length >= GlobalSearch::MIN_LENGTH
      people = Participant.search_full_name(@query).includes(:company).order(:first_name, :last_name, :id)
      @groups << [ "jovenes", "Jóvenes", people.jovenes, participants_path(query: @query) ] unless Current.user.jovenes_hidden?
      @groups << [ "staff", "Staff", people.staff, staff_participants_path(query: @query) ]
      @groups.map! { |kind, label, scope, url| [ kind, label, scope.limit(SUGGESTIONS).to_a, scope.count, url ] }
    end
    render layout: false
  end
end
