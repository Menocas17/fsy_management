require "test_helper"

class AppSettingTest < ActiveSupport::TestCase
  test "a request reads the whole table once, however many switches it asks for" do
    AppSetting.forget_values
    queries = count_queries do
      CompanyReveal.open?
      CompanyReveal.jovenes_open?
      AppSetting["ver_como_director"]
    end

    assert_equal 1, queries
  end

  test "writing forgets what was read, so the next read sees the new value" do
    assert CompanyReveal.open?

    CompanyReveal.close!
    assert_not CompanyReveal.open?

    AppSetting.find_by(key: CompanyReveal::KEY).update!(value: "1")
    assert CompanyReveal.open?
  end

  private
    def count_queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
end
