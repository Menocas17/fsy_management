require "application_system_test_case"

class InstallSheetTest < ApplicationSystemTestCase
  IPHONE_SAFARI_26 = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1".freeze
  IPHONE_CHROME = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/140.0.0.0 Mobile/15E148 Safari/604.1".freeze
  IPHONE_INSTAGRAM = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Instagram 390.0.0.0".freeze
  ANDROID_CHROME = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36".freeze

  IGNORE_REAL_INSTALL_PROMPT = <<~JS.freeze
    window.addEventListener('beforeinstallprompt', (event) => {
      if (event instanceof BeforeInstallPromptEvent) event.stopImmediatePropagation();
    }, true);
  JS

  HOLD_INSTALL_CONTROLLER = <<~JS.freeze
    window.tutorialStarts = 0;
    const realFetch = window.fetch;
    window.fetch = (url, options) => {
      if (String(url).endsWith('/tutorial') && options?.method === 'POST') window.tutorialStarts += 1;
      return realFetch(url, options);
    };
    new MutationObserver((_, observer) => {
      const element = document.querySelector('[data-install-url-value]');
      if (!element) return;
      element.dataset.controller = '';
      observer.disconnect();
    }).observe(document, { childList: true, subtree: true });
  JS

  setup do
    @ignore_prompt = cdp("Page.addScriptToEvaluateOnNewDocument", source: IGNORE_REAL_INSTALL_PROMPT)["identifier"]
  end

  teardown do
    cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @ignore_prompt) if @ignore_prompt
    cdp("Emulation.clearDeviceMetricsOverride")
    cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  test "on an iPhone the steps slide one by one and don't come back in the same visit" do
    phone(IPHONE_SAFARI_26)
    visit new_session_path

    within_sheet do
      assert_text "Instala FSY en tu iPhone"
      click_on "Ver cómo"
      assert_text "Toca ⋯ y luego Compartir"
      assert_no_text "Es el cuadrito con una flecha"
      click_on "Siguiente"
      assert_text "Elige «Agregar a inicio»"
      click_on "Siguiente"
      assert_text "Deja encendido «Abrir como app web»"
      click_on "Listo, ya la agregué"
    end
    assert_no_selector "dialog.install-sheet[open]"

    visit new_session_path
    assert_no_selector "dialog.install-sheet[open]"
  end

  test "the install video opens inside the sheet and comes back to where it was" do
    VideoTutorial.create!(title: "Instalar en iPhone", category: :primeros_pasos, roles: %w[consejero], install_platform: "ios",
                          file: { io: StringIO.new("video"), filename: "v.mp4", content_type: "video/mp4", identify: false })
    phone(IPHONE_SAFARI_26)
    visit new_session_path

    within_sheet do
      click_on "Ver video"
      assert_selector "video[data-platform=ios]"
      assert_no_text "Instala FSY en tu iPhone"
      click_on "Ya lo vi, seguir"
      assert_text "Instala FSY en tu iPhone"
    end
  end

  test "the installed app offers the notifications once and «Ahora no» snoozes it" do
    installed = cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
      Object.defineProperty(navigator, 'standalone', { value: true });
      Object.defineProperty(Notification, 'permission', { get: () => 'default' });
    JS
    phone(IPHONE_SAFARI_26)
    sign_in_as(User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria)), password: "Consejera1!")

    within("dialog[data-push-prompt][open]") { click_on "Ahora no" }
    assert_no_selector "dialog[data-push-prompt][open]"
    assert_selector "[data-step=install][data-done=true]"
    visit dashboard_path
    assert_no_selector "dialog[data-push-prompt][open]", wait: 1.5
  ensure
    cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: installed) if installed
  end

  test "on Android's browser too, but never on the same page as the install sheet" do
    with_push_permission("default") do
      phone(ANDROID_CHROME)
      sign_in_as(create_counselor, password: "Consejera1!")
      execute_script("sessionStorage.clear(); localStorage.clear()")
      visit dashboard_path
      execute_script("window.dispatchEvent(Object.assign(new Event('beforeinstallprompt'), { prompt() {}, userChoice: Promise.resolve({ outcome: 'dismissed' }) }))")
      within_sheet do
        assert_text "Instala FSY en tu teléfono"
        click_on "Ahora no"
      end
      sleep 1.2
      assert_no_selector "dialog[open]"

      visit dashboard_path
      within("dialog[data-push-prompt][open]") { assert_text "toca Permitir" }
    end
  end

  test "a phone that blocked the notifications gets the steps to unblock them, and finishes when it comes back" do
    with_push_permission("denied") do
      phone(ANDROID_CHROME)
      visit new_session_path
      execute_script("localStorage.setItem('fsy:install-snooze', String(Date.now() + 864e5))")
      sign_in_as(create_counselor, password: "Consejera1!")

      within("dialog[data-push-prompt][open]") do
        assert_text "Están bloqueadas en este teléfono"
        assert_text "Toca el ícono a la izquierda de la dirección"
        assert_no_text "Abre los Ajustes de tu iPhone"
        execute_script("window.pushPermission = 'granted'; document.dispatchEvent(new Event('visibilitychange'))")
        assert_button "Activar notificaciones"
        assert_no_text "Están bloqueadas"
        assert_no_text "toca Permitir"
      end
    end
  end

  test "a phone that allowed them but has no subscription is asked, one that has it isn't, nor a computer" do
    with_push_permission("granted") do
      phone(ANDROID_CHROME)
      visit new_session_path
      execute_script("localStorage.setItem('fsy:install-snooze', String(Date.now() + 864e5))")
      sign_in_as(create_counselor, password: "Consejera1!")
      assert_selector "dialog[data-push-prompt][open]"

      execute_script("localStorage.setItem('test:subscribed', '1')")
      visit dashboard_path
      assert_no_selector "dialog[data-push-prompt][open]", wait: 1.5

      execute_script("localStorage.removeItem('test:subscribed')")
      cdp("Emulation.clearDeviceMetricsOverride")
      visit dashboard_path
      assert_no_selector "dialog[data-push-prompt][open]", wait: 1.5, visible: :all
    end
  end

  test "Chrome on an iPhone points to its own share button" do
    phone(IPHONE_CHROME)
    visit new_session_path

    within_sheet do
      click_on "Ver cómo"
      assert_text "En Chrome está arriba, a la derecha de la dirección"
    end
  end

  test "inside Instagram it asks to open the app in Safari" do
    phone(IPHONE_INSTAGRAM)
    visit new_session_path

    within_sheet do
      assert_text "Ábrela en tu navegador"
      assert_selector "a[href^='x-safari-https://']", text: "Abrir en Safari"
    end
  end

  test "on Android the install button uses the phone's own prompt, and «Ahora no» snoozes it" do
    phone(ANDROID_CHROME)
    visit new_session_path

    execute_script(<<~JS)
      const event = new Event('beforeinstallprompt', { cancelable: true });
      event.prompt = () => { window.prompted = true; };
      event.userChoice = Promise.resolve({ outcome: 'accepted' });
      window.dispatchEvent(event);
    JS

    within_sheet do
      assert_text "Instala FSY en tu teléfono"
      click_on "Instalar"
      assert_text "¡Listo!"
      click_on "Entendido"
    end
    assert evaluate_script("window.prompted")

    execute_script("sessionStorage.clear()")
    visit new_session_path
    execute_script("window.dispatchEvent(Object.assign(new Event('beforeinstallprompt'), { prompt() {}, userChoice: Promise.resolve({ outcome: 'dismissed' }) }))")
    within_sheet { click_on "Ahora no" }

    execute_script("sessionStorage.clear()")
    visit new_session_path
    execute_script("window.dispatchEvent(Object.assign(new Event('beforeinstallprompt'), { prompt() {}, userChoice: Promise.resolve({ outcome: 'dismissed' }) }))")
    assert_no_selector "dialog.install-sheet[open]", wait: 0.5
  end

  test "Configuración opens it on demand, and a computer never sees it on its own" do
    sign_in_as(users(:one))
    assert_no_selector "dialog.install-sheet[open]", wait: 0.5

    phone(IPHONE_SAFARI_26)
    execute_script("localStorage.setItem('fsy:install-snooze', String(Date.now() + 864e5))")
    visit settings_path
    assert_no_selector "dialog.install-sheet[open]", wait: 0.5

    click_on "Instalar en este teléfono"
    within_sheet { assert_text "Instala FSY en tu iPhone" }
  end

  test "the tutorial waits for the sheet, and doesn't start in the browser once the app was added" do
    Rails.configuration.x.tutorial_autostart = true
    counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    phone(IPHONE_SAFARI_26)
    visit new_session_path
    within_sheet { click_on "Ahora no" }
    sign_in_as(counselor, password: "Consejera1!")
    assert_text "Hola, María"

    execute_script("sessionStorage.clear(); localStorage.clear()")
    visit dashboard_path
    within_sheet do
      assert_no_text "Hola, María"
      click_on "Ya la tengo instalada"
    end
    assert_no_selector ".tour-coach", wait: 1
  ensure
    Rails.configuration.x.tutorial_autostart = false
  end

  test "the tutorial waits for the sheet even when the sheet's controller loads after it" do
    Rails.configuration.x.tutorial_autostart = true
    counselor = User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    phone(IPHONE_SAFARI_26)
    visit new_session_path
    within_sheet { click_on "Ahora no" }
    sign_in_as(counselor, password: "Consejera1!")
    assert_selector ".tour-coach"

    execute_script("sessionStorage.clear(); localStorage.clear()")
    held = cdp("Page.addScriptToEvaluateOnNewDocument", source: HOLD_INSTALL_CONTROLLER)["identifier"]
    visit dashboard_path
    assert_eventually("El tutorial no cargó") do
      evaluate_script("!!window.Stimulus?.getControllerForElementAndIdentifier(document.querySelector('[data-controller=tour]'), 'tour')")
    end
    assert_equal 0, evaluate_script("window.tutorialStarts")

    execute_script("document.querySelector('[data-install-url-value]').dataset.controller = 'install'")
    within_sheet do
      assert_no_text "Hola, María"
      click_on "Ahora no"
    end
    assert_selector ".tour-coach", text: "Hola, María"
    assert_equal 1, evaluate_script("window.tutorialStarts")
  ensure
    cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: held) if held
    Rails.configuration.x.tutorial_autostart = false
  end

  test "in Ver como the superadmin sees it on the computer at phone width as a demo, and it saves nothing" do
    sign_in_as(users(:one))
    visit participant_path(participants(:maria))
    find("[data-view-as-participant]").click
    assert_text "Viendo como"
    assert_no_selector "dialog.install-sheet[open]", wait: 0.5

    resize_to_mobile
    visit dashboard_path
    within_sheet do
      assert_text "Instala FSY en tu iPhone"
      click_on "Android"
      assert_text "Instala FSY en tu teléfono"
      click_on "Instalar"
      assert_text "¡Listo!"
      click_on "Entendido"
    end
    assert_nil evaluate_script("localStorage.getItem('fsy:install-snooze')"), "la demo no calla la hoja de verdad"

    visit dashboard_path
    assert_no_selector "dialog.install-sheet[open]", wait: 0.5
    visit settings_path
    click_on "Instalar en este teléfono"
    within_sheet { assert_text "Instala FSY en tu iPhone" }
  end

  private
    def create_counselor
      User.create!(email_address: "maria@fsy.com", password: "Consejera1!", participant: participants(:maria))
    end

    def with_push_permission(permission)
      script = cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)["identifier"]
        window.pushPermission = '#{permission}';
        Object.defineProperty(Notification, 'permission', { get: () => window.pushPermission });
        PushManager.prototype.getSubscription = async () => localStorage.getItem('test:subscribed') && { endpoint: 'x', toJSON: () => ({}) };
      JS
      yield
    ensure
      cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script) if script
    end

    def phone(user_agent)
      cdp("Emulation.setUserAgentOverride", userAgent: user_agent)
      cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true, screenWidth: 390, screenHeight: 844)
      cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 1)
    end

    def within_sheet(&block)
      sheet = find("dialog.install-sheet[open]")
      sheet.synchronize do
        settled = sheet.evaluate_script("this.getAnimations().length == 0 && Math.abs(this.getBoundingClientRect().bottom - innerHeight) < 1")
        raise Capybara::ExpectationNotMet, "la hoja sigue subiendo" unless settled
      end
      within(sheet, &block)
    end

    def cdp(command, **params)
      page.driver.browser.execute_cdp(command, **params)
    end
end
