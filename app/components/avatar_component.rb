# frozen_string_literal: true

class AvatarComponent < ViewComponent::Base
  def initialize (participant:, is_profile: false, size: nil)
    @participant = participant
    @is_profile = is_profile
    @size = size
  end

  private

  def has_avatar?
    avatar_url.present?
  end

  def avatar_url
    return @avatar_url if defined?(@avatar_url)

    # El perfil la muestra a 92 px: la de 300. Las listas, a 28–40 px: la chica.
    @avatar_url = helpers.participant_thumb_url(@participant, size: @is_profile ? :thumb : :small)
  end

  def initials
    @participant.initials
  end

  def css_classes
    if @is_profile
      "w-[72px] h-[72px] md:w-[92px] md:h-[92px] rounded-panel md:rounded-panel shrink-0 text-2xl md:text-[28px] border-4 border-surface"
    elsif @size == :sm
      "w-7 h-7 rounded-avatar-sm shrink-0 text-meta"
    else
      "w-10 h-10 rounded-avatar shrink-0"
    end
  end

  def avatar_colors_for(name)
    self.class.colors_for(name)
  end

  # El color de unas iniciales sale del nombre: siempre el mismo para la misma persona (o compañía), y
  # distinto entre vecinos. Lo usan también los mosaicos de compañía (UiHelper#initials_tile).
  COLORS = [
    "bg-red-100 text-red-700",
    "bg-orange-100 text-orange-700",
    "bg-amber-100 text-amber-700",
    "bg-green-100 text-green-700",
    "bg-emerald-100 text-emerald-700",
    "bg-teal-100 text-teal-700",
    "bg-cyan-100 text-cyan-700",
    "bg-blue-100 text-blue-700",
    "bg-indigo-100 text-indigo-700",
    "bg-violet-100 text-violet-700",
    "bg-purple-100 text-purple-700",
    "bg-fuchsia-100 text-fuchsia-700",
    "bg-pink-100 text-pink-700",
    "bg-rose-100 text-rose-700",
    "bg-slate-100 text-slate-700"
  ].freeze

  def self.colors_for(name)
    return COLORS.last if name.blank?

    COLORS[name.sum % (COLORS.length - 1)]
  end
end
