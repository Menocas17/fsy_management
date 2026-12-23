require "test_helper"

# Varios controles solo tienen aria-label (el menú de cuenta, la cantidad del ajuste, el código del artículo).
Capybara.enable_aria_label = true
# En el CI corren cuatro Chrome a la vez: guardar una ficha con foto tardaba más de los 2 s de siempre en mostrar
# el aviso. Solo alarga lo que de todos modos iba a fallar.
Capybara.default_max_wait_time = 5

# Entre prueba y prueba Capybara (3.40.0, la última) borra cookies y localStorage con
# Storage.clearDataForOrigin(origin: "*"), y desde Chrome 158 «* is not a valid URL»: fallaba el teardown de
# cada prueba y lo guardado por una quedaba para la siguiente. Se borra lo mismo, origen por origen. Quitarlo
# cuando una versión de Capybara lo arregle.
module ClearStorageForEachOrigin
  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Storage.clearCookies")
    types = params[:storageTypes].to_s.split(",") - [ "cookies" ]
    return if types.empty?

    [ Capybara.current_session.server&.base_url, Capybara.app_host ].compact.uniq.each do |origin|
      super("Storage.clearDataForOrigin", origin: origin, storageTypes: types.join(","))
    end
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ClearStorageForEachOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # CHROME_BIN apunta a otro Chrome/Chromium cuando el del sistema no sirve (p. ej. un contenedor sin Chrome).
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
    options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
    # Chrome no arranca su sandbox como root (contenedores); fuera de ellos esto no aplica.
    options.add_argument("--no-sandbox") if Process.uid.zero?
    # Escritorio de verdad: con mouse. El Chrome sin pantalla de Linux (el del CI) se declara sin él (hover: none),
    # y lo que solo existe con mouse, como la X de las alertas ([@media(hover:none)]:hidden), desaparecía.
    # Las pruebas del teléfono siguen emulando el toque por CDP. SYSTEM_TEST_BLINK lo cambia para reproducir otro equipo.
    options.add_argument("--blink-settings=#{ENV.fetch("SYSTEM_TEST_BLINK", "primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4")}")
  end

  # El navegador se reusa entre pruebas: la que se achicó a teléfono (resize_to_mobile) dejaba angosta la ventana
  # de la siguiente, y una prueba de escritorio no encontraba el menú lateral. Cada una empieza en escritorio.
  setup do
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  # Entra por el formulario real, no por la cookie: así la prueba también cubre el inicio de sesión.
  def sign_in_as(user, password: "password")
    visit new_session_path
    fill_in "Correo electrónico", with: user.email_address
    fill_in "Contraseña", with: password
    click_on "Entrar"
    # Entrar dibuja el inicio entero (en la semana del FSY, con «Ahora», la preparación y las gráficas): con cuatro
    # Chrome en el CI pasaba de los 5 s de espera por defecto y la prueba se quedaba en /session/new.
    assert_current_path dashboard_path, wait: 15
  end

  def sign_out
    click_on "Menú de cuenta"
    click_on "Cerrar sesión"
    assert_current_path new_session_path
  end

  # Lo que el navegador guarda con un fetch de fondo, sin cambiar la página (terminar el tutorial): se espera a
  # que llegue a la base en vez de leerla en el acto.
  def assert_eventually(message = nil, wait: Capybara.default_max_wait_time)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait
    until yield
      flunk(message || "No pasó en #{wait} s") if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  # El ancho de un celular común, para las pruebas que cuidan el diseño en pantallas angostas.
  def resize_to_mobile
    page.driver.browser.manage.window.resize_to(390, 844)
  end
end
