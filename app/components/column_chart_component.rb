# frozen_string_literal: true

class ColumnChartComponent < ViewComponent::Base
  def initialize(labels:, values:, colors:, label:, height: 176)
    @labels = labels
    @values = values
    @colors = colors
    @label = label
    @height = height
  end

  private
    def bars
      top = [ @values.max.to_i, 1 ].max
      @labels.each_with_index.map do |label, index|
        value = @values[index].to_i
        { lines: Array(label), value: value, ratio: (value.to_f / top).round(4), color: @colors[index] }
      end
    end
end
