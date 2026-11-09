# Crea de una vez las cuentas de todas las fichas de unos roles, como «Crear cuenta» en cada ficha: una
# contraseña aleatoria que nadie conoce y el correo con el enlace para elegirla (PasswordsMailer.invitation).
# Lo corre `bin/rails 'cuentas:invitar[auxiliar]'`, que primero solo muestra a quiénes les llegaría.
# Se saltan las fichas que ya tienen cuenta; las sin correo, o con uno que ya usa otra cuenta, se listan aparte.
class AccountInvitations
  attr_reader :roles, :invited, :without_email, :email_taken, :left_for_later

  def initialize(roles:, limit: nil)
    @roles = Array(roles).map(&:to_s)
    unknown = @roles - Participant.rols.keys
    raise ArgumentError, "Rol desconocido: #{unknown.join(", ")}. Hay: #{Participant.rols.keys.join(", ")}" if unknown.any?
    raise ArgumentError, "Indica al menos un rol" if @roles.empty?

    @limit = limit
    scan
  end

  # Crea las cuentas y manda los correos. Devuelve [creadas, fallidas], con la ficha y el motivo en las fallidas.
  def run
    created, failed = [], []
    invited.each do |participant, email|
      user = User.create_for_participant(participant, email: email, email_confirmation: email)
      if user.persisted?
        PasswordsMailer.invitation(user, reason: :new).deliver_later
        AuditLog.create!(actor_name: "Administrador del sistema", action: "created", category: :cuentas,
                         target_type: "Participant", target_id: participant.id, target_name: participant.full_name,
                         summary: "Creó la cuenta de #{participant.full_name} (#{user.email_address})")
        created << [ participant, user.email_address ]
      else
        failed << [ participant, user.errors.full_messages.to_sentence ]
      end
    rescue ActiveRecord::RecordNotUnique
      failed << [ participant, "esta ficha o ese correo ya tienen una cuenta" ]
    end
    [ created, failed ]
  end

  private
    def scan
      @invited, @without_email, @email_taken, @left_for_later = [], [], [], 0
      candidates = Participant.where(rol: roles).where.missing(:user).order(:rol, :last_name, :first_name).to_a
      taken = User.where(email_address: candidates.filter_map { |p| normalize(p.email_address) }).pluck(:email_address).to_set
      seen = Set.new

      candidates.each do |participant|
        email = normalize(participant.email_address)
        if email.blank?
          without_email << participant
        elsif taken.include?(email) || !seen.add?(email)
          email_taken << [ participant, email ]
        elsif @limit.nil? || invited.size < @limit
          invited << [ participant, email ]
        else
          @left_for_later += 1
        end
      end
    end

    def normalize(email)
      email.to_s.strip.downcase.presence
    end
end
