# frozen_string_literal: true

class EmptyStateComponent < ViewComponent::Base
  renders_one :action

  def initialize(title:, text: nil, icon: "inbox", tone: :primary, name: nil)
    @title = title
    @text = text
    @icon = icon
    @tone = tone
    @name = name
  end
end
