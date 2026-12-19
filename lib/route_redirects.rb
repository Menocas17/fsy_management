# Las direcciones viejas en inglés de las compañías, llevadas a las nuevas (config/routes.rb): /companies/<id>/edit
# → /companias/<id>/editar, con los mismos parámetros. El controlador después lleva el id a la dirección con
# número y nombre, si quien la abre puede verla (ApplicationController#redirect_to_canonical).
module RouteRedirects
  SEGMENTS = { "overview" => "vista-general", "new" => "nueva", "edit" => "editar" }.freeze

  def self.spanish(base, rest, request)
    path = [ base, *rest.to_s.split("/").map { |segment| SEGMENTS.fetch(segment, segment) } ].join("/")
    request.query_string.present? ? "#{path}?#{request.query_string}" : path
  end
end
