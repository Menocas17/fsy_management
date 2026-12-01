namespace :agenda do
  desc "Reemplaza la agenda por la del Manual del consejero (días 1 a 5, lib/event_agenda.rb)"
  task manual: :environment do
    if Rails.env.production? && ENV["CONFIRMAR"] != "1"
      abort "Esto reemplaza la agenda de PRODUCCIÓN. Si es lo que quieres: CONFIRMAR=1 bin/rails agenda:manual"
    end

    database = ActiveRecord::Base.connection_db_config.configuration_hash
    linked = Assignment.where.not(activity_id: nil).count
    puts "Base: #{database[:host] || "local"} / #{database[:database]} (#{Rails.env})", "",
         "Se borran las #{Activity.count} actividades de la agenda y se cargan las #{EventAgenda::DAYS.sum(&:size)} del manual.",
         "Los devocionales y lo especial quedan a cargo de la dirección y los coordinadores."
    puts "Ojo: #{linked} asignaciones apuntan a una actividad de ahora y se quedarían sin ella." if linked.positive?
    puts "Escribe AGENDA para continuar:"

    abort "Cancelado: no se cambió nada." unless $stdin.gets.to_s.strip == "AGENDA"

    hosts = Participant.where(rol: %i[director coordinador]).order(:rol, :gender).to_a
    puts "✔ Agenda: #{EventAgenda.new(hosts: hosts).create} actividades"
  end
end

namespace :agenda do
  # Los recordatorios de «termina en 5 min · sigue…» (ActivityReminder) solo corren los días del evento, así que
  # esto los deja ver antes:
  #   bin/rails 'agenda:recordatorios[2027-01-12]'                 → todos los de ese día, sin enviar nada
  #   bin/rails 'agenda:recordatorios[2027-01-12 08:55]'           → los que saldrían a esa hora, sin enviar
  #   APLICAR=1 bin/rails 'agenda:recordatorios[2027-01-12 08:55]' → los envía de verdad (campanita y push),
  #                                                                  como si fuera esa hora (no en producción)
  # Cada actividad avisa una sola vez; REPETIR=1 vuelve a dejarlas sin avisar antes de enviar.
  desc "Muestra (o con APLICAR=1 envía) los recordatorios de la agenda de un día u hora del evento"
  task :recordatorios, [ :cuando ] => :environment do |_task, args|
    abort "Uso: bin/rails 'agenda:recordatorios[2027-01-12]' o '[2027-01-12 08:55]'" if args[:cuando].blank?

    moment = Time.zone.parse(args[:cuando]) or abort "No entendí la fecha «#{args[:cuando]}» (año-mes-día hora:min)."
    whole_day = !args[:cuando].include?(":")
    describe = lambda do |alert|
      who = alert.audience_todos? ? "Todos" : alert.target_roles.map { |role| Participant.role_label(role) }.join(", ")
      "  #{alert.title}\n    #{alert.body}\n    Para: #{who}"
    end

    unless Activity.event_days.cover?(moment.to_date)
      puts "Ojo: #{moment.to_date} no es día del evento (#{Activity.event_days.first} a #{Activity.event_days.last}): el trabajo no enviaría nada."
    end

    if whole_day
      reminders = ActivityReminder.preview(moment.to_date)
      puts "#{reminders.size} recordatorios el #{SpanishDates.long(moment.to_date, capitalize: false)}:", ""
      reminders.each { |reminder| puts "#{SpanishDates.clock(reminder[:at])}", describe.(reminder[:alert]), "" }
    elsif ENV["APLICAR"] == "1"
      abort "En producción no: enviaría alertas falsas a todo el mundo." if Rails.env.production?

      Activity.update_all(reminder_sent_at: nil) if ENV["REPETIR"] == "1"
      sent = ActivityReminder.send_due(now: moment)
      puts "Enviados #{sent.size} recordatorios (como si fueran las #{SpanishDates.clock(moment)}):", ""
      sent.each { |alert| puts describe.(alert), "" }
      puts "Ninguna actividad termina entre esa hora y 5 minutos después, o ya se avisó (REPETIR=1)." if sent.empty?
    else
      due = Activity.where(ends_at: moment..(moment + ActivityReminder::LEAD)).chronological
      alerts = due.flat_map { |activity| ActivityReminder.new(activity, moment).alerts }
      puts "A las #{SpanishDates.clock(moment)} saldrían #{alerts.size} recordatorios (sin enviar; APLICAR=1 los envía):", ""
      alerts.each { |alert| puts describe.(alert), "" }
    end
  end
end
