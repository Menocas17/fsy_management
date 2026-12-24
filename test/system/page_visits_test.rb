require "application_system_test_case"

class PageVisitsTest < ApplicationSystemTestCase
  setup do
    director = Participant.create!(first_name: "Dora", last_name: "Vega", age: 45, stake: "las_americas", shirt_number: "m", gender: "M", rol: :director)
    @user = User.create!(email_address: "dora@fsy.com", password: "Directora1!", participant: director)
    @juan = participants(:juan)
  end

  test "a ficha opened after Turbo prefetched it on hover counts once" do
    sign_in_as @user, password: "Directora1!"
    visit participants_path

    link = first("a[href^='#{participant_path(@juan)}']", minimum: 1)
    link.hover
    sleep 0.6
    link.click
    assert_current_path participant_path(@juan), ignore_query: true

    visits = -> { PageVisit.uncached { PageVisit.where("path LIKE ?", "#{participant_path(@juan)}%").to_a } }
    assert_eventually { visits.call.any? }
    sleep 1
    visits = visits.call
    assert_equal 1, visits.size
    assert_equal @juan.id, visits.first.participant_id
    assert visits.first.title.present?
  end
end
