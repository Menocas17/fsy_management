class Hotel::AccountsController < ApplicationController
  before_action :require_account_manager!
  before_action :set_account, only: %i[update destroy]

  def index
    @accounts = User.hotel.order(:hotel_name)
    @account = User.new
  end

  def create
    @account = User.new(params.expect(user: %i[hotel_name email_address]).merge(password: User.random_password))
    @account.errors.add(:hotel_name, :blank) if @account.hotel_name.blank?
    return render_with_errors if @account.errors.any? || !@account.save

    PasswordsMailer.invitation(@account, reason: :new).deliver_later
    record_audit!(category: :cuentas, action: "created", target: @account,
                  summary: "Creó la cuenta del hotel de #{@account.hotel_name} (#{@account.email_address})")
    redirect_to hotel_accounts_path, notice: "Cuenta creada. Le llegó a #{@account.email_address} un enlace para elegir su contraseña."
  rescue ActiveRecord::RecordNotUnique
    @account.errors.add(:email_address, :taken)
    render_with_errors
  end

  def update
    @account.revoke_password!
    PasswordsMailer.invitation(@account, reason: :reset).deliver_later
    record_audit!(category: :cuentas, action: "reset", target: @account,
                  summary: "Restableció la contraseña de la cuenta del hotel de #{@account.hotel_name}")
    redirect_to hotel_accounts_path, notice: "Se cerraron sus sesiones y le llegó a #{@account.email_address} un enlace nuevo."
  end

  def destroy
    @account.destroy!
    record_audit!(category: :cuentas, action: "destroyed", target: @account,
                  summary: "Quitó el acceso del hotel a #{@account.hotel_name} (#{@account.email_address})")
    redirect_to hotel_accounts_path, status: :see_other, notice: "#{@account.hotel_name} ya no puede entrar."
  end

  private
    def set_account
      @account = User.hotel.find(params[:id])
    end

    def render_with_errors
      @accounts = User.hotel.order(:hotel_name)
      render :index, status: :unprocessable_entity
    end

    def require_account_manager!
      redirect_to dashboard_path, alert: "No manejas las cuentas del hotel." unless can_manage_accounts?
    end
end
