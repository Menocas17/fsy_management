# Dónde va cada actividad en la cuadrícula de la semana (agenda/_week).
#
# La cuadrícula es una escala de tiempo: cada minuto vale unos píxeles y una actividad mide lo que dura. A
# 64 px la hora, un traslado de 10 minutos mediría 10 px, y no cabe ni el título; antes se le daba un alto
# mínimo y se montaba sobre la actividad siguiente. Aquí la escala se estira donde hace falta: cada actividad
# pide tantos píxeles por minuto como necesita para medir al menos MIN_BLOCK, y cada tramo de tiempo usa lo
# que pida la más exigente de las que lo cubren (nunca menos que la escala base). Como la escala es la misma
# para todos los días, las horas siguen alineadas entre columnas y con su etiqueta; solo las horas con
# actividades cortas salen más altas.
#
# Si dos actividades sí coinciden en el tiempo, van lado a lado (carriles), nunca una encima de otra.
class AgendaGridLayout
  BASE_PX_PER_MINUTE = 64 / 60.0
  # Lo que ocupa una actividad corta: 30 px de bloque (una línea de título) más 4 px de aire hasta la siguiente.
  MIN_BLOCK = 34
  GAP = 4

  Block = Struct.new(:top, :height, :lane, :lanes, keyword_init: true)

  def initialize(activities_by_day, hours)
    @activities_by_day = activities_by_day
    @first_minute = hours.first * 60
    @last_minute = (hours.last + 1) * 60
    build_scale
  end

  # Alto de la cuadrícula entera.
  def total_height
    y_at(@last_minute).round
  end

  # Alto de la fila de una hora (la etiqueta de la izquierda y las líneas de cada día).
  def hour_height(hour)
    (y_at((hour + 1) * 60) - y_at(hour * 60)).round(2)
  end

  def block(activity)
    blocks.fetch(activity.id)
  end

  private
    def spans
      @spans ||= @activities_by_day.flat_map do |day, activities|
        activities.map { |activity| [ activity, minutes(day, activity.starts_at), minutes(day, activity.ends_at) ] }
      end
    end

    # Minutos desde la medianoche del día de la actividad, recortados a las horas de la cuadrícula (una que
    # termina a medianoche termina en el minuto 1440).
    def minutes(day, time)
      ((time - day.in_time_zone) / 60).round.clamp(@first_minute, @last_minute)
    end

    def build_scale
      breakpoints = (@first_minute..@last_minute).step(60).to_a
      spans.each { |_, from, to| breakpoints << from << to }
      @breakpoints = breakpoints.uniq.sort

      @offsets = [ 0.0 ]
      @breakpoints.each_cons(2) do |from, to|
        rate = spans.filter_map { |_, start, finish| MIN_BLOCK.to_f / (finish - start) if start <= from && finish >= to && finish > start }
                    .max.to_f
        @offsets << @offsets.last + (to - from) * [ rate, BASE_PX_PER_MINUTE ].max
      end
    end

    def y_at(minute)
      index = @breakpoints.bsearch_index { |point| point >= minute } || (@breakpoints.size - 1)
      return @offsets[index] if @breakpoints[index] == minute || index.zero?

      # Entre dos puntos de corte la escala es lineal.
      from, to = @breakpoints[index - 1], @breakpoints[index]
      @offsets[index - 1] + (@offsets[index] - @offsets[index - 1]) * (minute - from) / (to - from)
    end

    def blocks
      @blocks ||= spans.group_by { |activity, _, _| activity.day }.each_with_object({}) do |(_, day_spans), result|
        lanes_for(day_spans).each do |(activity, from, to), lane, lanes|
          top = y_at(from)
          result[activity.id] = Block.new(top: (top + GAP / 2.0).round, height: (y_at(to) - top - GAP).round, lane: lane, lanes: lanes)
        end
      end
    end

    # Agrupa las que coinciden en el tiempo (encadenadas) y reparte cada grupo en carriles: cada actividad
    # toma el primer carril libre a su hora.
    def lanes_for(day_spans)
      groups = []
      day_spans.sort_by { |_, from, to| [ from, -to ] }.each do |span|
        if groups.any? && span[1] < groups.last[:ends]
          groups.last[:spans] << span
          groups.last[:ends] = [ groups.last[:ends], span[2] ].max
        else
          groups << { spans: [ span ], ends: span[2] }
        end
      end

      groups.flat_map do |group|
        lane_ends = []
        placed = group[:spans].map do |span|
          lane = lane_ends.index { |ends| ends <= span[1] } || lane_ends.size
          lane_ends[lane] = span[2]
          [ span, lane ]
        end
        placed.map { |span, lane| [ span, lane, lane_ends.size ] }
      end
    end
end
