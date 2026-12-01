namespace :novedades do
  desc "Anuncia en la campanita las novedades de config/changelog.yml que todavía no se anunciaron"
  task anunciar: :environment do
    announced = ChangelogEntry.announce_pending!
    puts announced.any? ? "Anunciadas: #{announced.map(&:title).join(", ")}" : "No hay novedades por anunciar."
  end

  desc "Programa el anuncio de las novedades pendientes para unos minutos después (lo usa bin/docker-entrypoint)"
  task programar: :environment do
    ChangelogAnnouncementJob.set(wait: ChangelogAnnouncementJob::DELAY).perform_later
    puts "Novedades: se anuncian en #{ChangelogAnnouncementJob::DELAY.in_minutes.to_i} minutos, con el contenedor nuevo ya solo."
  end
end
