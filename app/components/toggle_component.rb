# frozen_string_literal: true

class ToggleComponent < ViewComponent::Base
  def initialize(id:, label:, action:, target:, description: nil, controller: "preferences")
    @id = id
    @label = label
    @description = description
    @action = action
    @target = target
    @controller = controller
  end

  def input_data
    { action: "change->#{@controller}##{@action}" }.merge("#{@controller}_target": @target)
  end
end
