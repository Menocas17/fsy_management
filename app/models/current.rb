class Current < ActiveSupport::CurrentAttributes
  attribute :session, :viewing_as, :app_settings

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
