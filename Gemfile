source "https://rubygems.org"

gem "rails", "~> 8.1.4"
gem "propshaft"
gem "pg", "~> 1.7"
gem "puma", ">= 5.0"
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "jbuilder"

gem "bcrypt", "~> 3.1.7"

gem "tzinfo-data", platforms: %i[ windows jruby ]

gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

gem "bootsnap", require: false

gem "thruster", require: false

gem "image_processing", "~> 2.1"
# image_processing 2.x ya no trae ruby-vips: sin él Active Storage no genera variantes.
gem "ruby-vips", "~> 2.3", require: false

gem "aws-sdk-s3", require: false

group :development, :test do
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  gem "bundler-audit", require: false

  gem "brakeman", require: false

  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "web-console"

  gem "kamal", require: false
end

group :test do
  gem "capybara"
  gem "selenium-webdriver"
end

gem "tailwindcss-rails", "~> 4.7"

gem "hotwire-livereload", "~> 2.1", group: :development

gem "view_component"

gem "rails_icons", "~> 1.10"

gem "pagy", "~> 43.6"

gem "prawn", "~> 2.5"
gem "rqrcode", "~> 3.1"
gem "prawn-table", "~> 0.2.2"

# csv salió de la librería estándar en Ruby 3.4 y roo lo necesita. roo >= 3.0: la 2.x trae un rubyzip con CVE.
gem "roo", "~> 3.0"
gem "csv", "~> 3.3"
# json 3.0 rompe ActiveSupport::JSON.decode (todas las columnas jsonb): se queda en la 2.x.
gem "json", "~> 2.21", ">= 2.21.2"

gem "web-push", "~> 3.0"

gem "caxlsx", "~> 4.5"
