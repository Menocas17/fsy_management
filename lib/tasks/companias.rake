namespace :companias do
  # La misma carga que «Carga masiva › Compañías» con el archivo de la Iglesia + la compañía de cada joven
  # (CompanyRosterImporter), desde la consola, para ensayarla contra una copia de la base antes de subirla:
  #   bin/rails 'companias:cargar[compañias.xlsx]'            → dice qué pasaría con cada fila y no guarda nada
  #   APLICAR=1 bin/rails 'companias:cargar[compañias.xlsx]'  → la hace de verdad (queda su informe en la app)
  desc "Ensaya la carga de compañías con sus jóvenes: bin/rails 'companias:cargar[archivo.xlsx]' (APLICAR=1 para guardarla)"
  task :cargar, [ :archivo ] => :environment do |_, args|
    abort "Indica el archivo: bin/rails 'companias:cargar[compañias.xlsx]'" if args[:archivo].blank?
    abort "No existe el archivo #{args[:archivo]}" unless File.exist?(args[:archivo])
    abort "El archivo no trae nombre y apellido: es de solo compañías, súbelo desde la app." unless CompanyRosterImporter.roster?(args[:archivo])

    apply = ENV["APLICAR"] == "1"
    database = ActiveRecord::Base.connection_db_config.configuration_hash
    puts "Base: #{database[:host] || "local"} / #{database[:database]} (#{Rails.env})",
         apply ? "Se guarda de verdad." : "Ensayo: no se guarda nada (APLICAR=1 para guardarla).", ""

    started = Time.current
    ActiveRecord::Base.transaction do
      importer = CompanyRosterImporter.new(args[:archivo]).call
      abort importer.fatal if importer.fatal

      rows = importer.import.rows.to_a
      { "Ya estaban (solo cambia su compañía)" => rows.select(&:assigned?),
        "Entran nuevos" => rows.select(&:imported?),
        "Por resolver en el informe" => rows.select(&:pending?) }.each do |title, group|
        next if group.empty?

        puts "#{title}: #{group.size}"
        group.each do |row|
          detail = row.imported? ? "Compañía #{row.values["company_number"]}" : row.issues.map { _1["text"] }.join(" | ")
          puts "  Fila #{row.row_number} · #{row.participant&.full_name || row.name} · #{detail}"
        end
        puts
      end
      summary = importer.summary
      puts "#{summary.to_s.upcase_first} (#{(Time.current - started).round(1)} s)."
      puts "#{summary.unlisted} jóvenes del sistema no vienen en el archivo: se quedan como estaban." if summary.unlisted.positive?
      raise ActiveRecord::Rollback unless apply
    end
  end
end
