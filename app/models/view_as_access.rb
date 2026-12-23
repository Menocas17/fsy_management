module ViewAsAccess
  GROUPS = {
    "director" => "Matrimonio director",
    "director_logistica" => "Matrimonio director de logística",
    "coordinador" => "Coordinadores"
  }.freeze

  def self.key(rol)
    "ver_como_#{rol}"
  end

  def self.enabled?(rol)
    GROUPS.key?(rol.to_s) && AppSetting[key(rol)] == "1"
  end

  def self.set!(rol, enabled)
    AppSetting[key(rol)] = enabled ? "1" : "0"
  end
end
