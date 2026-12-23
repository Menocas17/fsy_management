# frozen_string_literal: true

class SegmentedToggleComponent < ViewComponent::Base
  BASE = "inline-flex shrink-0 max-sm:flex-1 justify-center items-center gap-1.5 h-9 px-2 sm:px-3.5 rounded-inner text-label whitespace-nowrap transition-colors"
  ACTIVE = "#{BASE} bg-surface dark:bg-muted shadow-sm font-bold text-ink-900".freeze
  IDLE = "#{BASE} font-semibold text-ink-500 hover:text-ink-900".freeze

  RAIL = "flex sm:inline-flex w-full sm:w-fit max-w-full overflow-x-auto p-1 gap-0.5 rounded-control bg-canvas border border-line dark:border-line-soft"
  FLOATING_RAIL = "flex sm:inline-flex w-full sm:w-fit max-w-full overflow-x-auto p-1 gap-0.5 rounded-control bg-surface/95 border border-line-soft shadow-md"

  def initialize(label:, items:, floating: false)
    @label = label
    @items = items
    @floating = floating
  end

  def call
    tag.nav(class: @floating ? FLOATING_RAIL : RAIL, aria: { label: @label }) do
      safe_join(@items.map { |item| link_for(item) })
    end
  end

  private
    def link_for(item)
      helpers.link_to(item[:href], class: item[:active] ? ACTIVE : IDLE,
                                   aria: { current: ("page" if item[:active]) }, data: data_for(item)) do
        safe_join([ (helpers.icon(item[:icon], class: "max-sm:hidden size-3.5") if item[:icon]), item[:text] ].compact)
      end
    end

    def data_for(item)
      data = item.fetch(:data, {})
      same_page = URI.parse(item[:href].to_s).path == helpers.request.path
      same_page ? { turbo_action: "replace" }.merge(data) : data
    rescue URI::InvalidURIError
      data
    end
end
