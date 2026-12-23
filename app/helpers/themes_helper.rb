module ThemesHelper
  def theme_name_flourish
    return unless rosa_theme?

    icon "flower-2", class: "inline-block size-3.5 ml-1 -mt-0.5 text-primary-500 dark:text-primary-300", "aria-hidden": "true"
  end

  def theme_avatar_flourish
    return unless rosa_theme?

    tag.span(icon("flower-2", class: "size-[11px] stroke-[2.5]"), "aria-hidden": "true",
      class: "absolute -right-1.5 -top-1.5 size-[17px] rounded-full bg-surface border border-line flex items-center justify-center text-primary-500 dark:text-primary-300 shadow-sm")
  end

  private
    def rosa_theme?
      Current.user&.theme == "rosa"
    end
end
