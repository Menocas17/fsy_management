# La carga de compañías con sus jóvenes: el archivo de la Iglesia con una columna más, la compañía de cada
# uno («Compañía», «Compañía real», «Número de compañía»). Por cada fila:
#
#   1. La compañía se crea si no existe («Compañía 7»).
#   2. Se busca al joven entre los que ya están (JovenMatcher: cédula, o nombre y fecha de nacimiento aunque
#      vengan escritos distinto o al revés).
#   3. Si ya estaba, se le pone esa compañía (solo la compañía: el resto de su ficha no se toca).
#      Si no estaba, entra con las reglas de la carga de jóvenes (ImportRowEvaluator), ya en su compañía.
#
# Queda guardada como cualquier carga (ParticipantImport), así que lo dudoso no entra y espera en su informe:
# alguien que se parece a varias fichas, una ficha de staff con el mismo nombre, un joven que viene dos veces
# en el archivo con compañías distintas, o un joven nuevo con algún problema o aviso de la carga de jóvenes.
class CompanyRosterImporter
  Summary = Struct.new(:created, :moved, :unchanged, :pending, :companies, :unlisted, keyword_init: true) do
    def to_s
      parts = []
      parts << "#{created} #{created == 1 ? "joven nuevo" : "jóvenes nuevos"}" if created.positive?
      parts << "#{moved} #{moved == 1 ? "asignado" : "asignados"} a su compañía" if moved.positive?
      parts << "#{unchanged} ya #{unchanged == 1 ? "estaba" : "estaban"} en la suya" if unchanged.positive?
      parts << "#{pending} por resolver" if pending.positive?
      parts << "#{companies} #{companies == 1 ? "compañía creada" : "compañías creadas"}" if companies.positive?
      parts.to_sentence(two_words_connector: " y ", last_word_connector: " y ").presence || "Nada cambió"
    end
  end

  attr_reader :import, :fatal, :summary

  # ¿El archivo trae personas (nombre y apellido) además de la compañía? Si no, es la carga de solo compañías.
  def self.roster?(file)
    columns = ParticipantImporter.new(file).columns
    columns.include?(:first_name) && columns.include?(:last_name)
  end

  def initialize(file, uploaded_by: nil)
    @file = file
    @uploaded_by = uploaded_by
  end

  def call
    reader = ParticipantImporter.new(@file)
    rows = reader.rows
    unless reader.columns.include?(:company_number)
      @fatal = "No se encontró la columna de la compañía («Compañía», «Compañía real» o «Número de compañía»)."
      return self
    end

    @summary = Summary.new(created: 0, moved: 0, unchanged: 0, pending: 0, companies: 0, unlisted: 0)
    @import = ParticipantImport.create!(filename: filename, uploaded_by: @uploaded_by,
                                        uploaded_by_name: @uploaded_by&.full_name || "Administrador del sistema")
    @matcher = JovenMatcher.new
    @companies = Company.all.index_by(&:number)
    @seen = Set.new

    rows = rows.map { |number, values| [ number, values.merge(rol: "joven") ] }
    repeats = repeated_rows(rows)
    rows.each { |number, values| process(number, values, repeats[number]) }
    @summary.unlisted = Participant.joven.where.not(id: @seen.to_a).count
    self
  rescue ParticipantImporter::UnreadableFile => error
    @fatal = error.message
    self
  end

  private
    def process(number, values, repeat_issue)
      company = company_for(values[:company_number])
      return pending(number, values, [ issue("Falta el número de compañía («#{values[:company_number]}»)") ]) unless company

      built = ImportRowEvaluator.new(values).build
      match = @matcher.match(first_name: built.first_name, last_name: built.last_name, birth_date: built.birth_date,
                             identity_document: built.identity_document)
      match.candidates.each { |candidate| @seen << candidate.id }

      if repeat_issue
        pending(number, values, [ issue(repeat_issue, match: match.participant) ])
      elsif match.ambiguous?
        pending(number, values, [ issue("Se parece a #{match.candidates.size} fichas (#{match.reason}): elige cuál es o corrige la fila") ] +
                                match.candidates.map { |candidate| issue("Podría ser #{candidate.full_name}", match: candidate) })
      elsif match.found?
        assign_existing(number, values, match.participant, company, match.reason)
      else
        create_new(number, values)
      end
    end

    def assign_existing(number, values, participant, company, reason)
      unless participant.joven?
        return pending(number, values, [ issue("Ya está en el sistema como #{participant.role_label.downcase}, no como joven (#{reason})", match: participant) ])
      end

      previous = participant.company
      if previous == company
        @summary.unchanged += 1
        note = "Ya estaba en la #{company.name}"
      else
        participant.company = company
        unless participant.save
          return pending(number, values, [ issue("No se le pudo poner la #{company.name}: #{participant.errors.full_messages.to_sentence}", match: participant) ])
        end

        @summary.moved += 1
        note = previous ? "Pasó de la #{previous.name} a la #{company.name}" : "Ya estaba en el sistema: quedó en la #{company.name}"
      end
      @import.rows.create!(row_number: number, values: values, status: :assigned, participant: participant,
                           issues: [ issue("#{note} (lo encontró por #{reason})", blocking: false) ])
    end

    # Mismo correo o mismo teléfono que otra ficha no la detiene: son hermanos con el contacto de sus papás
    # (en el archivo real, casi cien). Que sea o no la misma persona ya lo decidió JovenMatcher por nombre y
    # fecha. Mismo nombre con otra fecha, en cambio, sí espera.
    def create_new(number, values)
      evaluation = ImportRowEvaluator.new(values).evaluate
      issues = evaluation.issues.reject { |issue| issue["kind"] == ImportRowEvaluator::SHARED_CONTACT }
      participant = issues.empty? && evaluation.apply!(reevaluate: false)
      return pending(number, values, issues) unless participant

      @matcher.add(participant)
      @seen << participant.id
      @summary.created += 1
      @import.rows.create!(row_number: number, values: values, status: :imported, participant: participant)
    end

    def pending(number, values, issues)
      @summary.pending += 1
      @import.rows.create!(row_number: number, values: values, status: :pending, issues: issues)
    end

    # La misma persona dos veces en el archivo (mismas palabras del nombre y misma fecha): si las dos dicen la
    # misma compañía, la segunda sobra; si dicen compañías distintas, ninguna entra hasta que alguien decida.
    # { número de fila => texto del problema }.
    def repeated_rows(rows)
      groups = rows.group_by do |number, values|
        built = ImportRowEvaluator.new(values).build
        JovenMatcher.key(built.first_name, built.last_name, built.birth_date) || [ :fila, number ]
      end
      groups.values.select { |group| group.size > 1 }.each_with_object({}) do |group, repeats|
        numbers = group.map { |number, values| [ number, company_number(values[:company_number]) ] }
        if numbers.map(&:last).uniq.one?
          first = numbers.first.first
          numbers.drop(1).each { |number, _| repeats[number] = "Repetida: ya viene en la fila #{first}, con la misma compañía. Descártala." }
        else
          numbers.each do |number, _|
            others = numbers.reject { _1.first == number }.map { |other, company| "la fila #{other} (Compañía #{company || "sin número"})" }
            repeats[number] = "Viene dos veces con compañías distintas: también en #{others.to_sentence(last_word_connector: " y ")}. " \
                              "Corrige la compañía en la que va y descarta la otra"
          end
        end
      end
    end

    def company_for(value)
      number = company_number(value) or return
      @companies[number] ||= Company.create!(number: number).tap { @summary.companies += 1 }
    end

    def company_number(value)
      value.to_s[/\d+/]&.to_i
    end

    def issue(text, blocking: true, match: nil)
      { "text" => text, "blocking" => blocking, "match_id" => match&.id }
    end

    def filename
      @file.respond_to?(:original_filename) ? @file.original_filename : File.basename(@file.to_s)
    end
end
