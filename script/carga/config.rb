module Carga
  ADMIN = ENV.fetch("EMAIL_ADMIN")
  CONSEJERO = ENV.fetch("EMAIL_CONSEJERO")
  JOVEN = ENV.fetch("EMAIL_JOVEN")
  COMPANIA_ID = ENV.fetch("COMPANIA_ID")
  JOVEN_DE_LA_COMPANIA_ID = ENV.fetch("JOVEN_DE_LA_COMPANIA_ID")

  PANTALLAS = {
    JOVEN => [ "/dashboard", "/participants/myprofile", "/agenda" ],
    CONSEJERO => [ "/dashboard", "/companias/#{COMPANIA_ID}", "/participants/#{JOVEN_DE_LA_COMPANIA_ID}" ],
    ADMIN => [ "/dashboard", "/participants", "/companias", "/buscar?q=mar", "/notificaciones" ]
  }.freeze

  def self.percentil(ordenados, p) = ordenados[((ordenados.size - 1) * p).round]
end
