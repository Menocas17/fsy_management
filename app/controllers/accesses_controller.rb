class AccessesController < ApplicationController
  before_action :require_superadmin!

  def index
    @online = Session.online.includes(user: :participant).recent_first
    @sessions = Session.includes(user: :participant).recent_first.limit(100)
    @attempts = LoginAttempt.includes(user: :participant).recent
    @attempts = @attempts.where.not(result: :success) if params[:solo] == "fallidos"
    @attempts = @attempts.limit(150)
    @failed_today = LoginAttempt.where.not(result: :success).where(created_at: Date.current.all_day).count
    @granted = User.where(full_access_granted: true).includes(:participant).order(:email_address)
    @grant_candidates = User.full_access_candidates
    @checkin_granted = User.where(checkin_access_granted: true).includes(:participant).order(:email_address)
    @checkin_candidates = User.checkin_access_candidates
    @night_panel_granted = User.where(night_panel_access_granted: true).includes(:participant).order(:email_address)
    @night_panel_candidates = User.night_panel_access_candidates
  end

  def grant_full_access
    user = User.full_access_candidates.find_by(id: params[:user_id])
    return redirect_to accesses_path(anchor: "acceso-total"), alert: "Elige una cuenta de staff sin acceso total." unless user

    user.update!(full_access_granted: true)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le dio acceso total a #{user.participant.full_name} (#{user.email_address})")
    redirect_to accesses_path(anchor: "acceso-total"), notice: "#{user.participant.full_name} ahora tiene acceso total."
  end

  def revoke_full_access
    user = User.where(full_access_granted: true).find(params[:id])
    user.update!(full_access_granted: false)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le quitó el acceso total a #{user.participant&.full_name || user.email_address}")
    redirect_to accesses_path(anchor: "acceso-total"), notice: "Se quitó el acceso total a #{user.participant&.full_name || user.email_address}."
  end

  def grant_checkin_access
    user = User.checkin_access_candidates.find { |candidate| candidate.id.to_s == params[:user_id].to_s }
    return redirect_to accesses_path(anchor: "acceso-registro"), alert: "Elige una cuenta de staff que todavía no sea de registro." unless user

    user.update!(checkin_access_granted: true)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le dio los permisos de registro a #{user.participant.full_name} (#{user.email_address})")
    redirect_to accesses_path(anchor: "acceso-registro"), notice: "#{user.participant.full_name} ahora tiene los permisos de registro."
  end

  def revoke_checkin_access
    user = User.where(checkin_access_granted: true).find(params[:id])
    user.update!(checkin_access_granted: false)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le quitó los permisos de registro a #{user.participant&.full_name || user.email_address}")
    redirect_to accesses_path(anchor: "acceso-registro"), notice: "Se quitaron los permisos de registro a #{user.participant&.full_name || user.email_address}."
  end

  def grant_night_panel_access
    user = User.night_panel_access_candidates.find_by(id: params[:user_id])
    return redirect_to accesses_path(anchor: "acceso-conteo"), alert: "Elige la cuenta de un coordinador auxiliar que todavía no vea el conteo general." unless user

    user.update!(night_panel_access_granted: true)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le dio acceso al conteo general a #{user.participant.full_name} (#{user.email_address})")
    redirect_to accesses_path(anchor: "acceso-conteo"), notice: "#{user.participant.full_name} ahora ve el conteo de todas las compañías."
  end

  def revoke_night_panel_access
    user = User.where(night_panel_access_granted: true).find(params[:id])
    user.update!(night_panel_access_granted: false)
    record_audit!(category: :cuentas, action: "updated", target: user.participant,
                  summary: "Le quitó el acceso al conteo general a #{user.participant&.full_name || user.email_address}")
    redirect_to accesses_path(anchor: "acceso-conteo"), notice: "#{user.participant&.full_name || user.email_address} ya no ve el conteo general."
  end

  def destroy_session
    session_record = Session.find(params[:id])
    session_record.destroy
    notice = session_record == Current.session ? "Cerraste tu propia sesión." : "Se cerró la sesión de #{session_record.user.email_address}."
    redirect_to accesses_path, notice: notice
  end

  private
    def require_superadmin!
      redirect_to dashboard_path, alert: "Solo el administrador del sistema ve los accesos." unless Current.user&.superadmin?
    end
end
