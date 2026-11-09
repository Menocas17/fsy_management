namespace :cuentas do
  desc "Crea las cuentas de las fichas de uno o más roles y les manda el enlace: bin/rails 'cuentas:invitar[auxiliar,consejero]' (APLICAR=1 para mandarlo)"
  task :invitar, [ :rol ] => :environment do |_, args|
    roles = [ args[:rol], *args.extras ].compact_blank
    abort "Indica los roles: bin/rails 'cuentas:invitar[auxiliar]' (hay: #{Participant.rols.keys.join(", ")})" if roles.empty?

    # Gmail manda unos 100 correos al día por el Apps Script (config/apps_script_mail.rb): por tandas de 90,
    # para dejar lugar a los restablecimientos del día. LIMITE=0 los manda todos.
    limit = ENV.fetch("LIMITE", "90").to_i
    invitations = begin
      AccountInvitations.new(roles: roles, limit: limit.positive? ? limit : nil)
    rescue ArgumentError => error
      abort error.message
    end

    database = ActiveRecord::Base.connection_db_config.configuration_hash
    puts "Base: #{database[:host] || "local"} / #{database[:database]} (#{Rails.env})", ""

    puts "Recibirían el correo (#{invitations.invited.size}):"
    invitations.invited.each { |participant, email| puts "  #{participant.rol.ljust(18)} #{participant.full_name} <#{email}>" }
    puts "  Quedan #{invitations.left_for_later} para otra tanda (LIMITE=#{limit})." if invitations.left_for_later.positive?
    if invitations.without_email.any?
      puts "", "Sin correo en la ficha, se saltan (#{invitations.without_email.size}):"
      invitations.without_email.each { |participant| puts "  #{participant.rol.ljust(18)} #{participant.full_name}" }
    end
    if invitations.email_taken.any?
      puts "", "Con un correo que ya usa otra cuenta o se repite, se saltan (#{invitations.email_taken.size}):"
      invitations.email_taken.each { |participant, email| puts "  #{participant.rol.ljust(18)} #{participant.full_name} <#{email}>" }
    end
    puts ""

    if invitations.invited.empty?
      puts "No hay a quién invitar."
    elsif ENV["APLICAR"] == "1"
      require Rails.root.join("config/mail_delivery")
      unless MailDelivery.configured? || Rails.env.local?
        abort "Falta configurar el correo (MAIL_RELAY_URL y MAIL_RELAY_SECRET, o SMTP): no se creó nada."
      end

      created, failed = invitations.run
      puts "Listo: #{created.size} cuentas creadas; los correos salen por la cola."
      failed.each { |participant, reason| puts "  No se creó la de #{participant.full_name}: #{reason}" }
    else
      puts "No se creó nada. Para crearlas y mandar los correos: APLICAR=1 bin/rails 'cuentas:invitar[#{roles.join(",")}]'"
    end
  end
end
