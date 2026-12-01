require "application_system_test_case"

class VideoUploadTest < ApplicationSystemTestCase
  test "full access picks a video, it uploads with its poster before saving, and it plays" do
    sign_in_as(users(:one))
    visit new_video_path
    assert_button "Guardar", disabled: true

    # Sin ffmpeg en el CI: el propio Chrome graba dos segundos de un canvas animado y se eligen como archivo.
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
end
