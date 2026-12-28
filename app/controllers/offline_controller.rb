class OfflineController < ApplicationController
  allow_jovenes
  allow_unauthenticated_access only: :show
  before_action :leave_session_untouched, only: :pages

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

    def night_attendance_pages
      own_night_attendance_lists.map do |company, gender|
        { key: "conteo-#{company.id}-#{gender}", label: "Conteo · #{company.name} · #{NightAttendance.gender_label(gender).downcase}",
          url: company_night_attendance_path(company, genero: gender) }
      end
    end
end
