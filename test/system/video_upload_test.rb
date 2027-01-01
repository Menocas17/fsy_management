require "application_system_test_case"

class VideoUploadTest < ApplicationSystemTestCase
  test "full access picks a video, it uploads with its poster before saving, and it plays" do
    sign_in_as(users(:one))
    visit new_video_path
    assert_button "Guardar", disabled: true

    page.evaluate_async_script(<<~JS)
      const done = arguments[arguments.length - 1];
      const canvas = Object.assign(document.createElement('canvas'), { width: 320, height: 180 });
      const context = canvas.getContext('2d');
      const recorder = new MediaRecorder(canvas.captureStream(30), { mimeType: 'video/webm' });
      const chunks = [];
      recorder.ondataavailable = (event) => chunks.push(event.data);
      recorder.onstop = () => {
        const file = new File(chunks, 'baile.webm', { type: 'video/webm' });
        const input = document.querySelector('[data-video-upload-target=input]');
        const transfer = new DataTransfer();
        transfer.items.add(file);
        input.files = transfer.files;
        input.dispatchEvent(new Event('change', { bubbles: true }));
        done();
      };
      let frame = 0;
      const draw = () => { context.fillStyle = `hsl(${frame++ * 6}, 70%, 50%)`; context.fillRect(0, 0, 320, 180); };
      const timer = setInterval(draw, 33);
      recorder.start();
      setTimeout(() => { clearInterval(timer); recorder.stop(); }, 2000);
    JS

    assert_text "Listo. Revisa los datos y guarda.", wait: 20
    fill_in "Título", with: "Baile de bienvenida"
    click_on "Guardar"

    assert_text "Video subido."
    video = Video.recent.first
    assert_equal "video/webm", video.file.blob.content_type
    assert video.poster.attached?, "the poster comes from the video itself"

    assert_eventually("the browser loads the video") do
      page.evaluate_script("document.querySelector('[data-video-player]').readyState") >= 1
    end
  end

  test "when the storage refuses a light video, it goes with the form" do
    open_form
    break_requests "PUT"
    pick "pasos.mp4"
    assert_text "Video listo: se sube al guardar."
    fill_in "Título", with: "Pasos"
    click_on "Guardar"

    assert_text "Video subido."
    assert_equal [ "pasos.mp4", "video/mp4" ], Video.recent.first.file.blob.then { |blob| [ blob.filename.to_s, blob.content_type ] }
  end

  test "a failure says why, and «Intentar otra vez» sends the same file again" do
    open_form
    assert_text "Elige el video para poder guardar."
    pick "notas.txt", type: "text/plain"
    assert_text "«notas.txt» no es un video MP4, MOV o WebM."
    assert_no_button "Intentar otra vez"
    pick "vacio.mp4", content: ""
    assert_text "Si está dentro de un ZIP, extráelo primero"

    break_requests "POST"
    pick "pasos.mp4"
    assert_text "Se cortó la conexión y el video no se subió."
    assert_text "El video no se subió: mira el aviso de arriba."
    assert_button "Guardar", disabled: true

    page.execute_script("XMLHttpRequest.prototype.open = window.realOpen")
    click_on "Intentar otra vez"
    assert_text "Listo. Revisa los datos y guarda."
    assert_no_text "Se cortó la conexión"
    assert_button "Guardar", disabled: false
  end

  test "a video picked before the page finished loading its code uploads anyway" do
    open_form
    page.execute_script("document.querySelector('#video-form').removeAttribute('data-controller')")
    pick "pasos.mp4"
    assert_no_text "Listo. Revisa los datos y guarda."
    page.execute_script("document.querySelector('#video-form').dataset.controller = 'video-upload'")
    assert_text "Listo. Revisa los datos y guarda."
  end

  private
    def open_form
      sign_in_as(users(:one))
      visit new_video_path
      assert_button "Guardar", disabled: true
    end

    def pick(name, type: "video/mp4", content: "no es un video de verdad")
      page.execute_script(<<~JS, name, type, content)
        const input = document.querySelector('[data-video-upload-target=input]');
        const transfer = new DataTransfer();
        transfer.items.add(new File([ arguments[2] ], arguments[0], { type: arguments[1] }));
        input.files = transfer.files;
        input.dispatchEvent(new Event('change', { bubbles: true }));
      JS
    end

    def break_requests(verb)
      page.execute_script(<<~JS, verb)
        const verb = arguments[0];
        window.realOpen = XMLHttpRequest.prototype.open;
        XMLHttpRequest.prototype.open = function (method, url, ...rest) {
          return window.realOpen.call(this, method, method === verb ? 'http://localhost:1/' : url, ...rest);
        };
      JS
    end
end
