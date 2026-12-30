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
      pages = [ { key: "agenda", label: "Agenda de hoy", url: agenda_path, details_url: agenda_day_details_path } ]
      pages << { key: "qr", label: "Mi QR", url: participant_qr_path(me) } if me
      pages << { key: "quien-dirige", label: "Quién dirige", url: activity_leads_path } if helpers.company_leads
      pages + night_attendance_pages + manual_pages
    end

    def manual_pages
      Manual.with_attached_file.where(kind: Manual.kinds_for(Current.user)).order(:kind).select(&:available?).map do |manual|
        { key: "manual-#{manual.kind}", label: manual.title, url: read_manual_path(manual.kind), manual: helpers.manual_copy_data(manual) }
      end
    end

    def night_attendance_pages
      own_night_attendance_lists.map do |company, gender|
        { key: "conteo-#{company.id}-#{gender}", label: "Conteo · #{company.name} · #{NightAttendance.gender_label(gender).downcase}",
          url: company_night_attendance_path(company, genero: gender) }
      end
    end
end
