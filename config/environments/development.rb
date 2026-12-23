require "active_support/core_ext/integer/time"

Rails.application.configure do
  config.enable_reloading = true

  config.eager_load = false

  config.consider_all_requests_local = true

  config.server_timing = true

  if Rails.root.join("tmp/caching-dev.txt").exist?
    config.action_controller.perform_caching = true
    config.action_controller.enable_fragment_cache_logging = true
    config.public_file_server.headers = { "cache-control" => "public, max-age=#{2.days.to_i}" }
  else
    config.action_controller.perform_caching = false
  end

  config.cache_store = :memory_store

  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  config.active_storage.service = :local

  config.action_mailer.raise_delivery_errors = false

  config.action_mailer.perform_caching = false

  config.action_mailer.default_url_options =
    ENV["APP_HOST"].present? ? { host: ENV["APP_HOST"], protocol: "https" } : { host: "localhost", port: 3000 }

  config.action_mailer.delivery_method = :test
  if ENV["CORREO_EN_DESARROLLO"] == "1"
    require Rails.root.join("config/mail_delivery")
    MailDelivery.apply(config)
  end

  config.active_support.deprecation = :log

  config.active_record.migration_error = :page_load

  config.active_record.verbose_query_logs = true

  config.active_record.query_log_tags_enabled = true

  config.active_job.verbose_enqueue_logs = true

  config.action_dispatch.verbose_redirect_logs = true

  config.assets.quiet = true

  config.action_view.annotate_rendered_view_with_filenames = true

  config.action_cable.disable_request_forgery_protection = true

  config.hosts << /\A[a-z0-9-]+\.trycloudflare\.com\z/
  config.hosts << /\A[a-z0-9-]+\.ngrok(-free)?\.(app|io)\z/
  config.hosts << /\A192\.168\.\d{1,3}\.\d{1,3}\z/

  config.action_controller.raise_on_missing_callback_actions = true
end
