Rails.application.config.x.event_name = "FSY 2026"
Rails.application.config.x.event_region = "Managua-Caribe"
Rails.application.config.x.event_start_on = Date.new(2027, 1, 11)
Rails.application.config.x.event_end_on = Date.new(2027, 1, 16)
Rails.application.config.x.staff_start_on = Date.new(2027, 1, 10)
Rails.application.config.x.agenda_end_on = Date.new(2027, 1, 16)
Rails.application.config.x.event_start_hour = 7

# Apple rechaza un subject de mentira (example.com, localhost) y el iPhone no recibe nada.
push_host = ENV["APP_HOST"].presence || ENV["RENDER_EXTERNAL_HOSTNAME"].presence
Rails.application.config.x.push_subject = ENV["PUSH_SUBJECT"].presence ||
                                          (push_host ? "https://#{push_host}" : "mailto:fsy@example.com")
