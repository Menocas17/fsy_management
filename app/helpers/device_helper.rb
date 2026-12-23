module DeviceHelper
  def phone_hint?
    return @phone_hint if defined?(@phone_hint)

    response.headers["Vary"] = [ response.headers["Vary"].presence, "Sec-CH-UA-Mobile" ].compact.join(", ")
    @phone_hint = request.headers["Sec-CH-UA-Mobile"] == "?1"
  end

  def render_desktop_layout?
    !phone_hint?
  end

  def layout_split(classes)
    phone_hint? ? "" : classes
  end
end
