ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    fixtures :all

    setup do
      CompanyReveal.open!
      CompanyReveal.open_jovenes!
    end
  end
end

# Cada request lee AppSetting de nuevo (Current se reinicia); el hilo de la prueba no, así que olvida lo que leyó.
module ForgetAppSettingsAfterRequest
  def process(...)
    super
  ensure
    AppSetting.forget_values
  end
end
ActionDispatch::Integration::Session.prepend(ForgetAppSettingsAfterRequest)
