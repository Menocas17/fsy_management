module CompanyReveal
  KEY = "companias_abiertas_a_consejeros".freeze
  JOVENES_STAFF_KEY = "jovenes_abiertos_al_staff".freeze

  def self.open?
    AppSetting[KEY] == "1"
  end

  def self.open!
    AppSetting[KEY] = "1"
    # Un valor nunca guardado sigue al interruptor de las compañías (antes había uno solo).
    AppSetting[JOVENES_STAFF_KEY] = "0" if AppSetting[JOVENES_STAFF_KEY].nil?
  end

  def self.close!
    AppSetting[KEY] = "0"
    AppSetting[JOVENES_STAFF_KEY] = "0"
  end

  def self.jovenes_open?
    open? && AppSetting[JOVENES_STAFF_KEY] != "0"
  end

  def self.open_jovenes!
    AppSetting[JOVENES_STAFF_KEY] = "1"
  end

  def self.close_jovenes!
    AppSetting[JOVENES_STAFF_KEY] = "0"
  end

  ACTIONS = %w[companies_opened companies_closed].freeze
  JOVENES_STAFF_ACTIONS = %w[staff_jovenes_opened staff_jovenes_closed].freeze

  def self.last_jovenes_staff_change
    AuditLog.where(action: JOVENES_STAFF_ACTIONS).recent.first
  end

  def self.announce_jovenes!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tus jóvenes!",
                  body: "Dirección abrió los jóvenes: ya ves sus nombres y fichas, el Conteo y los cuartos.",
                  audience: :por_roles, target_roles: %w[consejero], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end

  JOVENES_KEY = "registro_finalizado".freeze
  JOVENES_ACTIONS = %w[registro_finished registro_reopened].freeze

  def self.open_to_jovenes?
    AppSetting[JOVENES_KEY] == "1"
  end

  def self.open_to_jovenes!
    AppSetting[JOVENES_KEY] = "1"
  end

  def self.close_to_jovenes!
    AppSetting[JOVENES_KEY] = "0"
  end

  def self.last_jovenes_change
    AuditLog.where(action: JOVENES_ACTIONS).recent.first
  end

  def self.announce_to_jovenes!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tu compañía!",
                  body: "Terminó el registro: ya ves tu compañía, tus consejeros, tu comedor y tu cuarto.",
                  audience: :por_roles, target_roles: [ "joven" ], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end

  def self.last_change
    AuditLog.where(action: ACTIONS).recent.first
  end

  def self.announce!(sender:, sender_name:)
    Alert.create!(title: "¡Ya puedes conocer a tu compañía!",
                  body: "Dirección abrió las compañías: ya ves a tu compañero(a) y el número de tu compañía.",
                  audience: :por_roles, target_roles: [ "consejero" ], priority: :importante,
                  sender: sender, sender_name: sender_name, link_path: "/mi-compania")
  end
end
