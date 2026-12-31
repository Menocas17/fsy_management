require "application_system_test_case"

class DocumentTrackingsOnPhoneTest < ApplicationSystemTestCase
  test "the stake cards never push the page sideways, however many people follow a stake" do
    [ "María Fernanda", "Carlos Alberto", "Ana Gabriela" ].each do |name|
      auxiliar = Participant.create!(first_name: name, last_name: "Hernández Montenegro", gender: "M", birth_date: Date.new(1995, 1, 1),
                                     rol: "auxiliar", stake: "bello_horizonte", ward: "la_rotonda", shirt_number: "m")
      StakeFollower.create!(participant: auxiliar, stake: "bello_horizonte")
    end
    sign_in_as(users(:one))
    resize_to_mobile

    [ document_trackings_path, document_tracking_path("bello_horizonte") ].each do |path|
      visit path
      assert_selector "[data-figure='identity']", minimum: 1
      assert_equal 0, evaluate_script("(() => { const main = document.querySelector('main'); return main.scrollWidth - main.clientWidth })()"), "#{path} se desliza de lado"
    end
  end
end
