class PasswordChangesController < ApplicationController
  allow_jovenes
  rate_limit to: 10, within: 3.minutes, only: :update,
             with: -> { redirect_to edit_password_change_path, alert: "Intenta de nuevo más tarde." }
  before_action -> { redirect_to settings_path, alert: "Sal de «Ver como» para cambiar tu contraseña." if Current.viewing_as? }

  def edit
    @user = Current.user
  end

  def update
    @user = Current.user
    # password_challenge siempre va, aunque venga vacío: sin la clave Rails no verifica la actual.
    attributes = { password: params[:password], password_confirmation: params[:password_confirmation].to_s,
                   password_challenge: params[:password_challenge].to_s }

    if params[:password].blank?
      @user.errors.add(:password, :blank)
    elsif @user.update(attributes)
      @user.sessions.where.not(id: Current.session.id).destroy_all
      record_audit!(category: :cuentas, action: "reset", target: @user.participant,
                    summary: "Cambió su contraseña desde Configuración y se cerraron sus sesiones en otros dispositivos")
      return redirect_to settings_path, notice: "Tu contraseña se cambió. Se cerraron tus sesiones en otros dispositivos."
    end

    render :edit, status: :unprocessable_entity
  end
end
