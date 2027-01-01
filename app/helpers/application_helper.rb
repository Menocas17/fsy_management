module ApplicationHelper
  include RailsIcons::Helpers::IconHelper

  ICON_CACHE = Concurrent::Map.new
  ICON_CACHE_LIMIT = 2_000
  NEW_YEAR_ON = Date.new(2027, 1, 1)

  def event_dates_label(year: true)
    SpanishDates.span(Rails.configuration.x.event_start_on, Rails.configuration.x.event_end_on, year: year)
  end

  def new_year_greeting?
    Rails.configuration.x.new_year_greeting && Current.user&.persisted? && !Current.viewing_as? &&
      Time.zone.today == NEW_YEAR_ON && !Current.user.theme_greeting_pending?
  end

  def new_year_greeting_until
    NEW_YEAR_ON.end_of_day
  end

  # rails_icons lee y parsea el SVG en cada llamada; con los mismos argumentos sale idéntico, se memoiza por proceso.
  def icon(name, **options)
    return super if Rails.application.config.enable_reloading

    ICON_CACHE.clear if ICON_CACHE.size > ICON_CACHE_LIMIT
    ICON_CACHE.compute_if_absent([ name.to_s, options ]) { super.to_str.freeze }.html_safe
  end

  def storage_url(attachable)
    base = Rails.configuration.x.public_storage_url
    key = attachable.key if base.present?
    key.present? ? "#{base}/#{key}" : attachable
  end

  def submit_button_text(participant)
    if participant.new_record?
      "Crear"
    else
      "Actualizar"
    end
  end

  def toast_styles(type)
    case type.to_s
    when "notice" then "border-l-cat-green dark:border-l-cat-green"
    when "alert" then "border-l-cat-rose dark:border-l-cat-rose"
    else "border-l-primary-500 dark:border-l-primary-500"
    end
  end

  THUMB_URLS = ActiveSupport::Cache::MemoryStore.new(size: 4.megabytes)

  def participant_thumb_url(participant, size: :small)
    THUMB_URLS.fetch([ participant.id, participant.updated_at.to_f, size ], skip_nil: false) do
      next unless participant.avatar.attached?

      variant = participant.avatar.variant(size)
      variant = participant.avatar.variant(:thumb) if size == :small && variant.key.nil?
      url_for(storage_url(variant))
    end
  end

  def preload_thumbs(participants)
    missing = participants.reject { |participant| THUMB_URLS.exist?([ participant.id, participant.updated_at.to_f, :small ]) }
    ActiveRecord::Associations::Preloader.new(records: missing, associations: Participant::AVATAR_PRELOAD).call if missing.any?
    participants
  end

  def current_user_avatar_tag(options = {})
    size_classes = options[:class] || "w-9 h-9 text-body"
    participant = Current.user&.participant
    url = participant && participant_thumb_url(participant)

    if url
      image_tag url, alt: "Tu foto de perfil", class: "#{size_classes} rounded-avatar object-cover shrink-0"
    else
      initials = participant&.initials.presence || "FSY"

      content_tag(:span, initials, class: "#{size_classes} rounded-avatar shrink-0 bg-avatar-gradient text-white font-bold flex items-center justify-center")
    end
  end
end
