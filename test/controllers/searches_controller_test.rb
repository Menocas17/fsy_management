require "test_helper"

class SearchesControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as(users(:one)) }

  test "asks for a couple of letters before searching" do
    get search_path(q: "m")

    assert_response :success
    assert_select "[data-search-results]", text: /Escribe al menos 2 letras/
    assert_select "[data-search-group]", false
  end

  test "finds people without caring about accents, with a filter per group" do
    get search_path(q: "garcia")

    assert_select "[data-search-group='personas'] a[href='#{participant_path(participants(:maria))}']", text: /María García/
    assert_select "[data-search-filters] a[href='#{search_path(q: "garcia", tipo: "personas")}']", text: "Personas · 1"
  end

  test "finds companies by number, places by name and menu modules" do
    company = Company.create!(number: 12)
    get search_path(q: "12")
    assert_select "[data-search-group='companias'] a[href='#{company_path(company)}']"

    get search_path(q: "villa")
    assert_select "[data-search-group='estacas'] a[href='#{participants_path(stake: "villa_flor")}']", text: /Estaca Villa Flor/
    assert_select "[data-search-group='estacas'] a[href='#{participants_path(ward: "villa_venezuela")}']", text: /Barrio Villa Venezuela/

    get search_path(q: "enfermeria")
    assert_select "[data-search-group='modulos'] a[href='#{infirmary_visits_path}']", text: /Enfermería/
  end

  test "a filter shows only its group" do
    get search_path(q: "villa", tipo: "personas")

    assert_select "[data-search-group]", count: 0
    get search_path(q: "villa", tipo: "estacas")
    assert_select "[data-search-group]", count: 1
  end

  test "inventory items only show up for whoever can open the inventory" do
    item = Inventory.create!(name: "Materiales").items.create!(name: "Marcadores", unit: "u")

    get search_path(q: "marcador")
    assert_select "[data-search-group='inventario'] a[href='#{inventory_item_path(item)}']"

    counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    sign_in_as(counselor)
    get search_path(q: "marcador")
    assert_select "[data-search-group='inventario']", false
    assert_select "[data-search-results]", text: /Sin resultados/
  end

  test "the desktop bar suggests jóvenes and staff, each with a link to its whole list" do
    Participant.create!(first_name: "Juana", last_name: "Rivas", age: 15, stake: "villa_flor", shirt_number: "m", gender: "M", rol: "joven")

    get search_suggestions_path(q: "jua")
    assert_response :success
    assert_select "turbo-frame#desktop_search_suggestions [data-desktop-search-group='jovenes']" do
      assert_select "h2", text: /Jóvenes\s*2/
      assert_select "a[role=option][href='#{participant_path(participants(:juan))}'][data-turbo-frame=_top]", text: /Juan Pérez/
      assert_select "a[data-desktop-search-all=jovenes][href='#{participants_path(query: "jua")}']", text: /Ver los jóvenes con «jua»/
    end
    assert_select "[data-desktop-search-group='staff']", false, "no staff matches, so no empty group"

    get search_suggestions_path(q: "maria garcia")
    assert_select "[data-desktop-search-group='staff'] a[href='#{participant_path(participants(:maria))}']", text: /María García.*Consejero/m
    assert_select "[data-desktop-search-group='staff'] a[data-desktop-search-all=staff][href='#{staff_participants_path(query: "maria garcia")}']"

    get search_suggestions_path(q: "zzz")
    assert_select "[data-desktop-search-empty]", text: /Nadie coincide con «zzz»/
    get search_suggestions_path(q: "j")
    assert_select "[data-desktop-search-results]", false, "one letter asks for nothing"
  end

  test "with the jóvenes closed the suggestions bring only staff, without company numbers" do
    CompanyReveal.close!
    company = Company.create!(number: 7)
    participants(:juan).update!(company: company)
    logistica = Participant.create!(first_name: "Juan", last_name: "Logística", age: 30, stake: "villa_flor", shirt_number: "m",
                                    gender: "H", rol: "logistica", company: company)
    sign_in_as(User.create!(email_address: "log@fsy.com", password: "Prueba123!", participant: logistica))

    get search_suggestions_path(q: "juan")
    assert_select "[data-desktop-search-group='jovenes']", false
    assert_select "[data-desktop-search-group='staff']", text: /Ya asignada/
    assert_select "[data-desktop-search-group='staff']", text: /Compañía 7/, count: 0
  end

  test "the staff and jóvenes lists find the full name without accents, as the suggestions do" do
    get staff_participants_path(query: "maria garcia")
    assert_select "a[href^='#{participant_path(participants(:maria))}?']"
    get participants_path(query: "juan perez")
    assert_select "a[href^='#{participant_path(participants(:juan))}?']"
  end
end
