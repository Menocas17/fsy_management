class AgendaGridLayout
  BASE_PX_PER_MINUTE = 64 / 60.0
  MIN_BLOCK = 34
  GAP = 4

  Block = Struct.new(:top, :height, :lane, :lanes, keyword_init: true)

  def initialize(activities_by_day, hours)
    @activities_by_day = activities_by_day
    @first_minute = hours.first * 60
    @last_minute = (hours.last + 1) * 60
    build_scale
  end

  def total_height
    y_at(@last_minute).round
  end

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
