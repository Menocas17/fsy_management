# frozen_string_literal: true

class ChipComponent < ViewComponent::Base
  def initialize(label:, tone: :neutral, icon: nil, wrap: false, data: {})
    @label = label
    @tone = tone
    @icon = icon
    @wrap = wrap
    @data = data
  end

  def call
    tag.span(class: "inline-flex items-center gap-1 px-2.5 text-label font-bold #{@wrap ? "min-h-6 py-1 rounded-control leading-tight" : "h-6 rounded-full whitespace-nowrap"} #{Tones.tint(@tone)}",
             data: { chip: @tone }.merge(@data)) do
      safe_join([ (helpers.icon(@icon, class: "size-3.5 shrink-0") if @icon), @label ].compact)
    end
  end
end
