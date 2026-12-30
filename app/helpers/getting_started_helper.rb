module GettingStartedHelper
  GETTING_STARTED_STEPS = {
    install: [ "Instala la app en tu teléfono", "Se abre con un toque y no tienes que buscar el enlace." ],
    push: [ "Activa las notificaciones", "Te llegan los avisos aunque tengas la app cerrada." ],
    video: [ "Mira un video de tu rol", "Duran menos de un minuto y te enseñan paso a paso." ]
  }.freeze

  def getting_started_action(step, &)
    classes = "w-full flex items-center gap-3 py-3 text-left rounded-inner cursor-pointer hover:bg-sunken/70 transition-colors"
    case step
    when :install then tag.button(type: "button", class: classes, data: { install_open: true }, &)
    when :push then link_to("#{settings_path}#settings-push", class: classes, &)
    when :video then link_to(video_tutorials_path, class: classes, &)
    end
  end
end
