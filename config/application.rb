require_relative "boot"

require "rails/all"

Bundler.require(*Rails.groups)

module FsyManagement
  class Application < Rails::Application
    config.load_defaults 8.1

    config.autoload_lib(ignore: %w[assets tasks])

   config.time_zone = "America/Managua"
   config.generators do |g|
      g.orm :active_record, primary_key_type: :uuid
    end

    config.i18n.default_locale = :es

    config.x.password_reset_emails = false
    config.x.tutorial_autostart = true
    config.x.new_year_greeting = true
    config.x.headcounts = false
  end
end
