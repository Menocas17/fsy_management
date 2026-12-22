# frozen_string_literal: true

class StatTileComponent < ViewComponent::Base
  def initialize(value:, label:, icon:, tone: :primary, size: :lg, href: nil, hint: nil, data: {}, value_data: {}, short_label: nil)
    @value = value
    @label = label
    @icon = icon
    @tone = tone
    @size = size
    @href = href
    @hint = hint
    @data = @href.to_s.start_with?("#") ? { turbo: false }.merge(data) : data
    @value_data = { stat_value: true }.merge(value_data)
    @short_label = short_label
  end

  private
    def large? = @size == :lg

    def wrapper_classes
      if large?
        helpers.card_classes("flex flex-col items-start gap-2.5 p-3.5 md:flex-row md:items-center md:gap-4 md:px-5 md:py-[18px]#{" transition-[background-color,transform] duration-200 ease-out hover:bg-canvas dark:hover:bg-muted/40 active:scale-[0.98]" if @href}")
      else
        "relative flex flex-col items-start gap-2 md:flex-row md:items-center md:gap-3 p-3.5 rounded-tile #{@href ? "bg-surface border border-line shadow-sm transition-colors hover:bg-muted hover:border-primary-300 dark:hover:border-primary-500" : "bg-sunken"}"
      end
    end
end
