# frozen_string_literal: true

class PageComponent < ViewComponent::Base
  WIDTHS = { page: "max-w-page", form: "max-w-form" }.freeze

  renders_one :intro
  renders_one :actions

  def initialize(width: :page, data: {}, banner: false)
    @width = WIDTHS.fetch(width)
    @data = data
    @banner = banner
  end

  def top_padding
    @banner ? "pt-3 md:pt-8" : "pt-6 md:pt-8"
  end
end
