# La cuenta de una ficha: crearla o restablecerla. En los dos casos la persona recibe por correo un enlace
# para elegir su contraseña (PasswordsMailer.invitation); nadie más la conoce nunca. Quién puede, en
# Authorization#can_create_account_for? y #can_reset_account_of?.
class ParticipantAccountsController < ApplicationController
  before_action :set_participant

  def create
    unless can_create_account_for?(@participant)
      return redirect_to participant_path(@participant), alert: "No puedes crear una cuenta para esta ficha."
    end

    email, confirmation = chosen_email
    user = User.transaction do
      User.create_for_participant(@participant, email: email, email_confirmation: confirmation).tap do |created|
        save_email_on_ficha(created.email_address) if created.persisted?
      end
    end
    if user.persisted?
      PasswordsMailer.invitation(user, reason: :new).deliver_later
      record_audit!(category: :cuentas, action: "created", target: @participant,
                    summary: "Creó la cuenta de #{@participant.full_name} (#{user.email_address})")
      redirect_to participant_path(@participant),
                  notice: "Se creó la cuenta de #{@participant.full_name}. Le llegó a #{user.email_address} un enlace " \
                          "para elegir su contraseña (vale #{User::INVITATION_VALID_FOR.in_days.to_i} días).#{link_for_testing(user)}"
    else
      redirect_to participant_path(@participant), alert: "No se creó la cuenta: #{user.errors.full_messages.to_sentence}."
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to participant_path(@participant), alert: "No se creó la cuenta: esta ficha o ese correo ya tienen una."
  end

  def update
    unless can_reset_account_of?(@participant)
      return redirect_to participant_path(@participant), alert: "No puedes restablecer la contraseña de esta cuenta."
    end

    user = @participant.user
    previous_email = user.email_address
    # «A otro correo»: la persona ya no usa el de su cuenta. El nuevo pasa a ser el de la cuenta y el de la ficha.
    if params[:email_choice] == "otro"
      user.email_address = params[:email_address]
      user.email_address_confirmation = params[:email_address_confirmation].to_s.strip
    end
    User.transaction do
      user.save!
      save_email_on_ficha(user.email_address) if user.email_address != previous_email
      user.revoke_password!
    end
    PasswordsMailer.invitation(user, reason: :reset).deliver_later
    summary = if user.email_address == previous_email
      "Restableció la contraseña de #{@participant.full_name} (#{user.email_address})"
    else
      "Cambió el correo de la cuenta de #{@participant.full_name} de #{previous_email} a #{user.email_address} y restableció su contraseña"
    end
    record_audit!(category: :cuentas, action: "reset", target: @participant, summary: summary)
    redirect_to participant_path(@participant),
                notice: "Se cerraron las sesiones de #{@participant.full_name} y le llegó a #{user.email_address} " \
                        "un enlace para elegir una contraseña nueva.#{link_for_testing(user)}"
  rescue ActiveRecord::RecordInvalid
    redirect_to participant_path(@participant), alert: "No se restableció: #{user.errors.full_messages.to_sentence}."
  rescue ActiveRecord::RecordNotUnique
    redirect_to participant_path(@participant), alert: "No se restableció: ese correo ya tiene una cuenta."
  end

  private
    def set_participant
      @participant = Participant.includes(:user).find(params[:participant_id])
    end

    # «Usar el de su ficha» no pide escribirlo de nuevo: ya está en la ficha. Si no, el escrito dos veces.
    def chosen_email
      if params[:email_choice] == "ficha" && @participant.email_address.present?
        [ @participant.email_address, @participant.email_address ]
      else
        [ params[:email_address], params[:email_address_confirmation] ]
      end
    end

    # La cuenta y la ficha quedan con el mismo correo. Sin validar el resto de la ficha: una ficha cargada
    # a medias (sin talla, por ejemplo) no debe impedir que se le cree la cuenta.
    def save_email_on_ficha(email)
      return if @participant.email_address.to_s.strip.downcase == email

      @participant.email_address = email
      @participant.save!(validate: false)
    end

    # En desarrollo sin correo real (los correos solo van al log), el enlace se muestra aquí para poder probar.
    def link_for_testing(user)
      return "" unless Rails.env.development? && ActionMailer::Base.delivery_method != :smtp

      " (Correo no enviado en desarrollo; enlace: #{edit_password_url(user.invitation_token)})"
    end
end
