require "test_helper"

class SimpleModeTest < ActionDispatch::IntegrationTest
  setup do
    @company = Company.create!(number: 7)
    participants(:juan).update!(company: @company)
    Membership.create!(associable: @company, participant: participants(:maria))
    @counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
  end

  test "the counselor gets the bottom bar with their company, their QR in the center and the rest in Más" do
    sign_in_as(@counselor)
    get dashboard_path

    assert_select "nav[data-bottom-nav]" do
      assert_select "a[data-bottom-nav-item='Inicio'][aria-current='page'][href='#{dashboard_path}']"
      assert_select "a[data-bottom-nav-item='Mi compañía'][href='#{company_path(@company)}']"
      assert_select "button[data-bottom-nav-item='Mi QR'][data-dialog-name='qr']"
      assert_select "a[data-bottom-nav-item='Agenda'][href='#{agenda_path}']"
      assert_select "[data-bottom-nav-item='Buscar']", false
    end
    assert_equal [ "Escanear gafete", "Conteo", "Asignaciones", "Enfermería", "Jóvenes", "Staff", "Compañías", "Organigrama", "Manuales", "Videos", "Tutoriales", "Cuartos", "Mapa del hotel",
                   "Mi perfil", "Configuración", "Novedades" ],
                 css_select("dialog[data-dialog-name='mas'] [data-more-items] [data-more-item]").map { |item| item.text.squish }
    assert_select "button[aria-label='Abrir menú']", false
    assert_select "#mobile-menu", false
    assert_select "[data-controller~='mobile-menu']", false
  end

  test "the bottom bar's QR is asked for when its dialog opens, not drawn with every page" do
    sign_in_as(@counselor)
    get agenda_path

    frame = "turbo-frame##{ActionView::RecordIdentifier.dom_id(participants(:maria), :qr)}"
    assert_select "nav[data-bottom-nav] ~ dialog[data-dialog-name='qr'] #{frame}[loading='lazy'][src='#{participant_qr_path(participants(:maria))}']"
    assert_select "dialog[data-dialog-name='qr'] [role='img'] > svg", false

    get participant_qr_path(participants(:maria))
    assert_response :success
    assert_select "#{frame} [role='img'] > svg", 1
    assert_select "#{frame}", text: /#{participants(:maria).full_name}/
  end

  test "without simple mode the phone still gets its drawer" do
    @counselor.update!(simple_mode: false)
    sign_in_as(@counselor)
    get dashboard_path

    assert_select "#mobile-menu nav[aria-label='Navegación principal']"
    assert_select "[data-controller~='mobile-menu']"
  end

  test "the counselor's home shows their own figures, and two charts, without a way to the full dashboard" do
    sign_in_as(@counselor)
    get dashboard_path

    assert_select "[data-simple-kpis]" do
      assert_select "a[data-simple-kpi='Mis jóvenes']", text: /1\s*Mis jóvenes/
      assert_select "a[data-simple-kpi='Enfermería'][href='#{infirmary_visits_path}']", text: /0/ do
        assert_select "[data-kpi-badge]", text: "Ahora"
      end
      assert_select "[data-simple-kpi='Conteo']", text: /Sin pasar/
    end
    assert_select "a[data-full-stats]", false
  end

  test "direction gets the search in the center and its QR inside Más" do
    director = participants(:maria).dup
    director.update!(rol: :director, first_name: "Rosa")
    sign_in_as(User.create!(email_address: "rosa@fsy.com", password: "Director1!", participant: director))
    get dashboard_path

    assert_select "a[data-bottom-nav-item='Buscar'][href='#{search_path}']"
    assert_select "a[data-bottom-nav-item='Compañías'][href='#{companies_path}']"
    assert_select "[data-bottom-nav-item='Mi QR']", false
    assert_select "dialog[data-dialog-name='mas'] button[data-dialog-name='qr']", text: /Mi QR/
    assert_equal [ "Mi QR", "Escanear gafete", "Reportes", "Conteo", "Asignaciones", "Enfermería", "Historial", "Jóvenes", "Staff", "Organigrama", "Reserva", "Documentos", "Autorregistro",
                   "Manuales", "Videos", "Tutoriales", "Registro", "Alertas", "Áreas", "Inventario", "Comidas", "Finanzas", "Cuartos", "Mapa del hotel", "Acceso del hotel",
                   "Mi perfil", "Configuración", "Novedades" ],
                 css_select("dialog[data-dialog-name='mas'] [data-more-items] [data-more-item]").map { |item| item.text.squish }
    assert_select "[data-simple-kpi='Jóvenes']"
    assert_select "[data-simple-kpi='Staff']"
  end

  test "between the bar and Más every role reaches each module of its side menu" do
    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    Participant::ROLE_LABELS.each_key do |rol|
      person = participants(:maria).dup
      person.update!(rol: rol, first_name: "Persona", last_name: rol)
      user = User.create!(email_address: "#{rol}@fsy.com", password: "Persona123!", participant: person)
      sign_in_as(user)
      get dashboard_path
      reached = css_select("nav[data-bottom-nav] a, [data-more-items] a").map { |link| link["href"] }
      user.update!(simple_mode: false)
      get dashboard_path
      modules = css_select("#mobile-menu nav a").map { |link| link["href"] }
      assert_operator modules.size, :>, 3, rol
      assert_empty modules - reached, rol
    end
  end

  test "Registro's committee gets Registro in the center, Documentos beside it, and Inventario and its QR inside Más" do
    registrar = participants(:maria).dup
    registrar.update!(rol: :logistica, first_name: "Rita", logistics_area: LogisticsArea.create!(name: "Registro", checkin: true))
    sign_in_as(User.create!(email_address: "rita@fsy.com", password: "Registro1!", participant: registrar))
    get dashboard_path

    assert_select "a[data-bottom-nav-item='Registro'][href='#{checkins_path}'] [data-tour='center']"
    assert_select "a[data-bottom-nav-item='Documentos'][href='#{document_submissions_path}']"
    assert_select "[data-bottom-nav-item='Mi QR']", false
    more = css_select("dialog[data-dialog-name='mas'] [data-more-items] [data-more-item]").map { |item| item.text.squish }
    assert_equal [ "Mi QR", "Escanear gafete" ], more.first(2)
    assert_not_includes more, "Registro", "ya está en el centro"
    assert_not_includes more, "Documentos", "ya está en la barra"
    assert_includes more, "Inventario"
  end

  test "a logistics area picks its button in the bar and Más keeps everything else" do
    CompanyReveal.open!
    CompanyReveal.open_jovenes!
    area = LogisticsArea.create!(name: "Publicidad y redes")
    member = participants(:maria).dup
    member.update!(rol: :logistica, first_name: "Rita", logistics_area: area)
    sign_in_as(User.create!(email_address: "rita@fsy.com", password: "Registro1!", participant: member))
    everything = [ "Compañías", "Configuración", "Cuartos", "Enfermería", "Escanear gafete", "Inventario", "Jóvenes", "Manuales", "Mapa del hotel", "Mi perfil", "Novedades", "Organigrama", "Staff", "Tutoriales", "Videos" ]
    more = -> { css_select("dialog[data-dialog-name='mas'] [data-more-items] [data-more-item]").map { |item| item.text.squish }.sort }

    get dashboard_path
    assert_select "a[data-bottom-nav-item='Inventario']"
    assert_equal everything - [ "Inventario" ], more.call

    { "companias" => [ "Compañías", companies_path, "Compañías" ], "videos" => [ "Videos", videos_path, "Videos" ],
      "jovenes" => [ "Jóvenes", participants_path, "Jóvenes" ], "mapa" => [ "Mapa", room_map_path, "Mapa del hotel" ],
      "dietas" => [ "Dietas", participants_path(care: "diet"), nil ] }.each do |button, (text, url, in_more)|
      area.update!(menu_button: button)
      get dashboard_path
      assert_select "a[data-bottom-nav-item='#{text}'][href='#{url}']"
      assert_equal everything - [ in_more ], more.call, button
    end

    get participants_path(care: "diet")
    assert_response :success
    assert_select "a[data-bottom-nav-item='Dietas'][aria-current='page']"

    CompanyReveal.close!
    get dashboard_path
    assert_select "button[data-bottom-nav-item='Dietas'][data-controller='locked-access']"
  end

  test "switching it off in Configuración brings back the side menu" do
    sign_in_as(@counselor)
    get settings_path
    assert_select "#settings-simple button[role='switch'][aria-checked='true']"

    patch simple_mode_settings_path, params: { simple_mode: "0" }
    assert_redirected_to settings_path(anchor: "settings-simple")
    assert_not @counselor.reload.simple_mode?

    get dashboard_path
    assert_select "nav[data-bottom-nav]", false
    assert_select "[data-simple-kpis]", false
    assert_select "button[aria-label='Abrir menú']"

    patch simple_mode_settings_path, params: { simple_mode: "1" }
    assert @counselor.reload.simple_mode?
  end

  test "the joven gets their own bar: their company, their QR, the agenda and only their things in Más" do
    CompanyReveal.open_to_jovenes!
    sign_in_as(User.create!(email_address: "juan@fsy.com", password: "Joven1234!", participant: participants(:juan)))

    get dashboard_path
    assert_select "nav[data-bottom-nav]" do
      assert_select "a[data-bottom-nav-item='Mi compañía'][href='#{my_company_path}']"
      assert_select "button[data-bottom-nav-item='Mi QR']"
    end
    assert_equal [ "Mi perfil", "Manuales", "Videos", "Tutoriales", "Configuración" ],
                 css_select("dialog[data-dialog-name='mas'] [data-more-items] [data-more-item]").map { |item| item.text.squish }
    assert_select "dialog[data-dialog-name='mas'] form[action='#{session_path}'][data-turbo-confirm='¿Cerrar sesión?'] button[data-more-sign-out]", text: /Cerrar sesión/
    assert_select "[data-joven-home] [data-joven-company][href='#{my_company_path}']", text: /Compañía 7/
    assert_select "[data-joven-latest-alert]", false
    assert_select "[data-simple-kpis]", false
    assert_select "button[aria-label='Menú de cuenta']", false
    assert_select "header a[data-profile-link][href='#{myprofile_participants_path}']"
    assert_select "aside" do
      assert_select "a[href='#{myprofile_participants_path}']", text: /Mi perfil/
      assert_select "a[href='#{changelog_path}']", false
      assert_select "a[href='#{settings_path}']", text: /Configuración/
      assert_select "form[data-turbo-confirm='¿Cerrar sesión?'] button[data-aside-sign-out]", text: /Cerrar sesión/
    end

    get settings_path
    assert_select "#settings-simple"
    assert_select "#settings-opening", false
  end

  test "viewing as someone doesn't change their setting" do
    sign_in_as(users(:one))
    post view_as_path, params: { participant_id: participants(:maria).id }

    patch simple_mode_settings_path, params: { simple_mode: "0" }
    assert_redirected_to settings_path
    assert @counselor.reload.simple_mode?
  end
end
