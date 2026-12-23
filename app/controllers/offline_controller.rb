# El modo sin conexión (ver el service worker, app/views/pwa/service-worker.js.erb).
#
# show: la página «Sin conexión» que el service worker guarda al instalarse y muestra cuando una página no abre
# sin red. Es la misma para todos (no lleva nada de nadie): lo de cada persona (su QR, la agenda, su Conteo) lo
# lee del teléfono con JavaScript.
#
# pages: qué páginas guarda el teléfono de quien entró para abrirlas sin red. offline_controller.js lo pide de
# vez en cuando (no en cada página) y le pasa la lista al service worker, que las descarga.
class OfflineController < ApplicationController
  allow_jovenes
  allow_unauthenticated_access only: :show

  def show
    render layout: "offline"
  end

  def pages
    return render(json: { pages: [] }) if Current.viewing_as?

    render json: { pages: offline_pages }
  end

  private
    def offline_pages
      me = Current.user.participant
      pages = [ { key: "agenda", label: "Agenda de hoy", url: agenda_path } ]
      pages << { key: "qr", label: "Mi QR", url: participant_qr_path(me) } if me
      pages + night_attendance_pages
    end

    # Las listas del Conteo que pasa esta persona esta noche (Authorization#own_night_attendance_lists).
    def night_attendance_pages
      own_night_attendance_lists.map do |company, gender|
        { key: "conteo-#{company.id}-#{gender}", label: "Conteo · #{company.name} · #{NightAttendance.gender_label(gender).downcase}",
          url: company_night_attendance_path(company, genero: gender) }
      end
    end
end
