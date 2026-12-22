class Current < ActiveSupport::CurrentAttributes
  attribute :session, :viewing_as

  def user
    viewing_as || real_user
  end

  def real_user
    session&.user
  end

  def viewing_as?
    viewing_as.present?
  end
end
