require "test_helper"

class PageVisitTest < ActiveSupport::TestCase
  test "under Puma the visit is saved once the page has gone out, not before" do
    request = ActionDispatch::TestRequest.create("rack.response_finished" => [])
    user = users(:one)

    assert_no_difference -> { PageVisit.count } do
      PageVisit.record(request: request, user: user, path: "/agenda", title: "Agenda")
    end
    assert_difference -> { PageVisit.count }, 1 do
      request.env["rack.response_finished"].each { |callback| callback.call(request.env, 200, {}, nil) }
    end
  end

  test "a visit that fails to save never breaks the page" do
    request = ActionDispatch::TestRequest.create
    assert_nothing_raised do
      PageVisit.record(request: request, user: User.new(id: SecureRandom.uuid, email_address: "x@x"), path: "/", title: nil)
    end
  end
end
