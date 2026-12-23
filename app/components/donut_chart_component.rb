# frozen_string_literal: true

class DonutChartComponent < ViewComponent::Base
  SIZE = 180
  THICKNESS = 27
  GAP = 3

  def initialize(values:, colors:, label:, total: nil)
    @values = values
    @colors = colors
    @label = label
    @total = total
  end

  private
    def radius = (SIZE - THICKNESS) / 2.0
    def circumference = 2 * Math::PI * radius

    def arcs
      sum = @values.sum.to_f
      return [] unless sum.positive?

      gap = @values.count(&:positive?) > 1 ? GAP : 0
      offset = 0.0
      @values.each_with_index.filter_map do |value, index|
        next unless value.positive?

        length = circumference * value / sum
        arc = { color: @colors[index], dash: [ length - gap, 0.01 ].max.round(2), offset: (-offset).round(2) }
        offset += length
        arc
      end
    end
end
