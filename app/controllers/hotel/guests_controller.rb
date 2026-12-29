class Hotel::GuestsController < Hotel::BaseController
  COLUMNS = %i[id first_name last_name identity_document room].freeze

  after_action -> { response.headers["Cache-Control"] = "no-store" }

  def index
    @query = params[:q].to_s.strip.first(60)
    jovenes = Participant.jovenes.coming
    guests = jovenes.select(COLUMNS).order(Arel.sql("NULLIF(room, '') NULLS LAST"), :first_name, :last_name, :id)
    @total = jovenes.count
    @without_number = jovenes.where("btrim(coalesce(identity_document, '')) = ''").count
    guests = matching(guests) if @query.present?
    @pagy, @guests = pagy(guests, limit: 20)
  end

  private
    def matching(guests)
      return guests.search_full_name(@query) unless @query.match?(/\d/)

      document = @query.upcase.gsub(/[^0-9A-Z]/, "")
      guests.where(room: @query).or(guests.where("identity_document LIKE ?", "#{Participant.sanitize_sql_like(document)}%"))
    end
end
