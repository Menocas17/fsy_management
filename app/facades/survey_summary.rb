# El resumen de una encuesta, pregunta por pregunta: cuántos eligieron cada opción, el promedio de los números,
# las últimas respuestas escritas. Lee todas las respuestas una vez (son cientos, no miles).
class SurveySummary
  LATEST_TEXTS = 5

  Item = Data.define(:field, :answered, :options, :stats, :latest)

  def initialize(survey)
    @survey = survey
    @responses = survey.responses.includes(:participant).order(created_at: :desc).to_a
  end

  def total
    @responses.size
  end

  def items
    @items ||= @survey.fields.map { |field| item_for(field) }
  end

  private
    def item_for(field)
      values = @responses.map { |response| [ response, response.answers[field["id"]] ] }.select { |_, value| value.present? }
      options = stats = latest = nil
      case field["type"]
      when "single_choice", "multiple_choice"
        counts = Hash.new(0)
        values.each { |_, value| Array(value).each { |option| counts[option] += 1 } }
        options = field["options"].map { |option| [ option, counts[option] ] }
      when "yes_no"
        options = [ [ "Sí", values.count { |_, value| value == "si" } ], [ "No", values.count { |_, value| value == "no" } ] ]
      when "number"
        numbers = values.map(&:last).grep(Numeric)
        stats = numbers.any? ? { "Promedio" => (numbers.sum.to_f / numbers.size).round(1), "Mínimo" => numbers.min, "Máximo" => numbers.max } : {}
      when "date"
        dates = values.map(&:last).filter_map { |value| Date.iso8601(value) rescue nil }
        stats = dates.any? ? { "La más temprana" => dates.min.strftime("%d/%m/%Y"), "La más tardía" => dates.max.strftime("%d/%m/%Y") } : {}
      when "short_text", "long_text"
        latest = values.first(LATEST_TEXTS).map { |response, value| [ response.participant.full_name, value ] }
      end
      Item.new(field: field, answered: values.size, options: options, stats: stats, latest: latest)
    end
end
