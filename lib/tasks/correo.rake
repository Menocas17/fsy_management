namespace :correo do
  desc "Manda un correo de prueba por la cuenta configurada: bin/rails correo:prueba[tu@correo.com]"
  task :prueba, [ :destino ] => :environment do |_, args|
    destino = args[:destino].presence || abort("Indica a quién: bin/rails correo:prueba[tu@correo.com]")
    require Rails.root.join("config/mail_delivery")
    unless ActionMailer::Base.delivery_method.in?(%i[ apps_script smtp ])
      abort "Aquí los correos no salen de verdad. En desarrollo: CORREO_EN_DESARROLLO=1 bin/rails correo:prueba[...]"
    end
    unless MailDelivery.configured?
      abort "Falta MAIL_RELAY_URL y MAIL_RELAY_SECRET (config/apps_script_mail.rb) o SMTP_USERNAME, SMTP_PASSWORD y MAILER_FROM (config/smtp_mail.rb)"
    end

    SmtpCheckMailer.check(destino).deliver_now
    via = ActionMailer::Base.delivery_method == :apps_script ? "el Apps Script" : SmtpMail.settings[:address]
    puts "Enviado a #{destino} por #{via}."
  end

  desc "Cruza el Excel del formulario de confirmación de correo con los consejeros: bin/rails 'correo:confirmar[archivo.xlsx]' (APLICAR=1 para guardarlo)"
  task :confirmar, [ :archivo ] => :environment do |_, args|
    abort "Indica el archivo: bin/rails 'correo:confirmar[respuestas.xlsx]'" if args[:archivo].blank?
    abort "No existe el archivo #{args[:archivo]}" unless File.exist?(args[:archivo])

    database = ActiveRecord::Base.connection_db_config.configuration_hash
    puts "Base: #{database[:host] || "local"} / #{database[:database]} (#{Rails.env})", ""

    confirmations = begin
      EmailConfirmations.new(args[:archivo])
    rescue EmailConfirmations::UnreadableFile => error
      abort error.message
    end

    puts "#{confirmations.results.size} respuestas (la última de cada persona).", ""
    confirmations.by_status.each do |status, results|
      puts "#{EmailConfirmations::STATUSES.fetch(status)} (#{results.size}):"
      results.each do |result|
        who = result.participant ? result.participant.full_name : "—"
        line = format("  fila %-3d %-34s → %-36s %s", result.row.number, result.row.name.truncate(34), result.row.email, who)
        line += "  (#{result.detail})" if result.detail
        puts line
      end
      puts ""
    end

    if confirmations.changes.empty?
      puts "No hay correos que cambiar."
    elsif ENV["APLICAR"] == "1"
      puts "Listo: #{confirmations.run} correos cambiados (quedan en Historial)."
    else
      puts "#{confirmations.changes.size} correos cambiarían. No se guardó nada. Para guardarlo: APLICAR=1 bin/rails 'correo:confirmar[#{args[:archivo]}]'"
    end
  end
end
