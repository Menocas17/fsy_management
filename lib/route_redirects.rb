module RouteRedirects
  SEGMENTS = { "overview" => "vista-general", "new" => "nueva", "edit" => "editar" }.freeze

  def self.spanish(base, rest, request)
    path = [ base, *rest.to_s.split("/").map { |segment| SEGMENTS.fetch(segment, segment) } ].join("/")
    request.query_string.present? ? "#{path}?#{request.query_string}" : path
  end
end
