require "test_helper"

class StrictLocalsTest < ActiveSupport::TestCase
  test "every partial declares its locals" do
    missing = Dir[Rails.root.join("app/views/**/_*.erb")].reject { |file| File.read(file).start_with?("<%# locals: (") }

    assert_empty missing.map { |file| file.delete_prefix("#{Rails.root}/") }, "Declara los locals en la primera línea: <%# locals: (…) -%>"
  end

  test "partials read their locals directly, never through local_assigns" do
    offenders = Dir[Rails.root.join("app/{views,components}/**/*.erb")].select { |file| File.read(file).include?("local_assigns") }

    assert_empty offenders.map { |file| file.delete_prefix("#{Rails.root}/") }
  end
end
