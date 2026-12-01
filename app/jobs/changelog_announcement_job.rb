# Anuncia las novedades de config/changelog.yml que faltan (ChangelogEntry.announce_pending!). bin/docker-entrypoint
# lo deja programado unos minutos después del arranque, no lo corre ahí mismo: durante un deploy el contenedor
# viejo sigue vivo y comparte la cola, y si tomaba el envío del push y Kamal lo apagaba a la mitad, el trabajo
# quedaba abandonado hasta que la cola lo recuperaba, minutos después. Pasado DELAY ya solo queda el nuevo.
class ChangelogAnnouncementJob < ApplicationJob
  queue_as :default

  DELAY = 3.minutes

  def perform
    ChangelogEntry.announce_pending!
  end
end
