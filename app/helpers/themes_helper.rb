module ThemesHelper
  # La flor junto al nombre de quien tiene el tema rosa (User::THEMES): en la barra de arriba y en el menú de cuenta.
  def theme_name_flourish
    return unless Current.user&.theme == "rosa"

    icon "flower-2", class: "inline-block size-3.5 ml-1 -mt-0.5 text-primary-500 dark:text-primary-300", "aria-hidden": "true"
  end
end
