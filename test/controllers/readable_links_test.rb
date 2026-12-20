require "test_helper"

# Las direcciones de las compañías con su número y nombre (docs/enlaces_legibles.md), sin destapar lo que dirección
# tiene cerrado.
class ReadableLinksTest < ActionDispatch::IntegrationTest
  setup do
    @auxiliar_company = AuxiliarCompany.create!(name: "Auxiliar Alfa")
    @company = Company.create!(number: 3, nickname: "Guerreros de Helamán", auxiliar_company: @auxiliar_company)
  end

  test "a company and an auxiliar company open by their number and name, and the list links to them so" do
    sign_in_as(users(:one))

    get companies_path
    assert_select "a[href^='/companias/3-guerreros-de-helaman']"
    get "/companias/3-guerreros-de-helaman"
    assert_response :success
    get "/companias-auxiliares/auxiliar-alfa"
    assert_response :success
  end

  test "an old address (the id, the English path or the name before) leads to today's, with its parameters" do
    sign_in_as(users(:one))

    get "/companias/#{@company.id}?volver=/dashboard"
    assert_redirected_to "/companias/3-guerreros-de-helaman?volver=%2Fdashboard"
    get "/companias/3-los-de-antes"
    assert_redirected_to "/companias/3-guerreros-de-helaman"
    get "/companies/#{@company.id}/edit"
    assert_redirected_to "/companias/#{@company.id}/editar"
    get "/auxiliar_companies/#{@auxiliar_company.id}"
    assert_redirected_to "/companias-auxiliares/#{@auxiliar_company.id}"
    follow_redirect!
    assert_redirected_to "/companias-auxiliares/auxiliar-alfa"
    get "/companias/99-no-existe"
    assert_response :not_found
  end

  test "whoever can't see the number yet, or nobody (mails, alerts), gets the id, never the number" do
    CompanyReveal.close!
    counselor = User.create!(email_address: "consejera@fsy.com", password: "Una-clave-larga-123", participant: participants(:maria))
    assert counselor.company_hidden?, "con las compañías cerradas"

    Current.set(viewing_as: counselor) do
      assert_equal @company.id, @company.to_param
      assert_equal @auxiliar_company.id, @auxiliar_company.to_param
    end
    assert_equal @company.id, @company.to_param, "sin nadie, el id"
    Current.set(viewing_as: users(:one)) { assert_equal "3-guerreros-de-helaman", @company.to_param }

    CompanyReveal.open!
    Current.set(viewing_as: User.find(counselor.id)) { assert_equal "3-guerreros-de-helaman", @company.to_param }
  ensure
    Current.reset
  end
end
