require "test_helper"

Capybara.enable_aria_label = true
Capybara.default_max_wait_time = 5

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

# Chrome responde «unknown error» si el elemento se reemplaza justo al leerlo, y Capybara solo reintenta con el error de elemento viejo.
module DetachedNodeIsStale
  def execute(...)
    super
  rescue Selenium::WebDriver::Error::UnknownError => error
    raise unless error.message.include?("does not belong to the document")

    raise Selenium::WebDriver::Error::StaleElementReferenceError, error.message
  end
end
Selenium::WebDriver::Remote::Bridge.prepend(DetachedNodeIsStale)

# Chrome calcula dónde hacer clic y lo hace después: si la hoja crece en medio (llega su detalle), el clic cae en otro lado.
module ClickOnceStill
  STILL = <<~JS.freeze
    const element = arguments[0], done = arguments[arguments.length - 1], deadline = performance.now() + 1000;
    let last = null;
    const look = () => {
      if (!element.isConnected || performance.now() > deadline) return done();
      const { x, y, width, height } = element.getBoundingClientRect();
      const place = [x, y, width, height].join();
      const loading = element.closest('dialog')?.querySelector('turbo-frame[busy]');
      if (!loading && place === last) return done();
      last = loading ? null : place;
      requestAnimationFrame(look);
    };
    look();
  JS

  def click(...)
    begin
      driver.browser.execute_async_script(STILL, native)
    rescue Selenium::WebDriver::Error::WebDriverError
    end
    super
  end
end
Capybara::Selenium::ChromeNode.prepend(ClickOnceStill)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ] do |options|
    options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"].present?
    options.add_argument("--no-sandbox") if Process.uid.zero?
    options.add_argument("--blink-settings=#{ENV.fetch("SYSTEM_TEST_BLINK", "primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4")}")
  end

  setup do
    page.driver.browser.manage.window.resize_to(1400, 1000)
  end

  # El navegador se comparte entre pruebas: la que emula un teléfono se lo dejaba a la siguiente.
  teardown do
    emulate_motion("")
    stop_emulating_phone
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  def sign_in_as(user, password: "password")
    visit new_session_path
    fill_in "Correo electrónico", with: user.email_address
    fill_in "Contraseña", with: password
    click_on "Entrar"
    # Con cuatro Chrome en el CI el inicio completo pasaba de los 5 s de espera por defecto.
    assert_current_path dashboard_path, wait: 15
  end

  def sign_out
    click_on "Menú de cuenta"
    click_on "Cerrar sesión"
    assert_current_path new_session_path
  end

  def assert_eventually(message = nil, wait: Capybara.default_max_wait_time)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait
    until yield
      flunk(message || "No pasó en #{wait} s") if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  def emulate_phone(width: 390, height: 844)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: height, deviceScaleFactor: 2, mobile: true)
  end

  # Con la hoja o el mapa todavía moviéndose, el clic cae donde el elemento ya no está.
  def reduce_motion
    emulate_motion("reduce")
  end

  def emulate_motion(value)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: value } ])
  end

  def stop_emulating_phone
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def resize_to_mobile
    page.driver.browser.manage.window.resize_to(390, 844)
  end
end
