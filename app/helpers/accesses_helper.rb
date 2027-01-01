module AccessesHelper
  RESULT_CHIPS = {
    "success" => "bg-cat-green/15 text-cat-green-ink",
    "failed" => "bg-cat-rose/15 text-cat-rose-ink",
    "blocked" => "bg-cat-amber/20 text-cat-amber-ink"
  }.freeze

  def ago_label(time)
    seconds = Time.current - time
    if seconds < 60 then "ahora"
    elsif seconds < 1.hour then "hace #{(seconds / 60).floor} min"
    elsif seconds < 1.day then "hace #{(seconds / 3600).floor} h"
    else SpanishDates.short_with_time(time)
    end
  end

  def login_result_chip(attempt)
    tag.span(attempt.result_label, class: "inline-flex items-center px-2.5 py-1 rounded-full text-meta font-bold whitespace-nowrap #{RESULT_CHIPS.fetch(attempt.result)}")
  end

  def account_label(user)
    user.participant || user.hotel? ? "#{user.full_name} · #{user.role_label}" : user.role_label
  end

  ACCESS_ROLES = %w[director coordinador director_logistica auxiliar consejero_asistente consejero logistica].freeze

  def access_menu_of(user)
    signed_in = Current.viewing_as
    Current.viewing_as = user
    build_nav_sections
  ensure
    Current.viewing_as = signed_in
  end

  def access_areas_note(item, areas)
    flags = AccessCatalog.areas_giving(item)
    names = areas.values_at(*flags).flatten.uniq
    names.any? ? names.to_sentence : "Sin área asignada"
  end
end
