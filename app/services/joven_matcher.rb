# ¿Esta fila de un Excel es alguien que ya está en el sistema? Lo usa la carga de compañías con jóvenes
# (CompanyRosterImporter), que tiene que encontrar a quien ya entró aunque el archivo lo escriba distinto.
#
# Busca por niveles, del más seguro al menos seguro, y se queda con el primero que encuentra a alguien:
#   1. La cédula, si viene.
#   2. La misma fecha de nacimiento y las mismas palabras del nombre completo, en cualquier orden y sin
#      importar acentos ni mayúsculas: «Lopez Fonseca / Nadiuska Vanessa» (nombre y apellido al revés) es
#      «Nadiuska Vanessa / López Fonseca».
#   3. La misma fecha de nacimiento, el nombre y el apellido comparten alguna palabra con la ficha, y uno de
#      los nombres contiene al otro («Ana Ruiz» y «Ana Victoria Ruiz Silva»). Teléfono y correo no cuentan:
#      los gemelos Julio David y Julio César Castro Jara tienen la misma fecha, el mismo teléfono y el mismo
#      correo de su mamá, y cada uno tiene una palabra que el otro no.
#   4. Una ficha sin fecha de nacimiento (entró solo con la edad) con exactamente las mismas palabras.
# Si un nivel encuentra a más de una persona, es ambiguo y lo decide alguien a mano.
#
# Las fichas se leen una sola vez (unas cientos) y se comparan en memoria: una consulta por fila tardaba.
class JovenMatcher
  Match = Struct.new(:participant, :candidates, :reason, keyword_init: true) do
    def found? = participant.present?
    def ambiguous? = candidates.size > 1
  end

  NONE = Match.new(participant: nil, candidates: [], reason: nil).freeze

  def initialize(scope = Participant.all)
    @people = scope.to_a.map { |participant| Person.new(participant) }
  end

  # values: la fila como la entiende la carga ({ first_name:, last_name:, birth_date: (Date), … }).
  def match(first_name:, last_name:, birth_date:, identity_document: nil)
    row = Person.from_values(first_name:, last_name:, birth_date:, identity_document:)
    return NONE if row.tokens.empty? && row.document.nil?

    tiers(row).each do |reason, candidates|
      next if candidates.empty?

      return Match.new(participant: (candidates.first.participant if candidates.one?), candidates: candidates.map(&:participant), reason: reason)
    end
    NONE
  end

  # Una ficha que acaba de entrar en esta misma carga: así la fila repetida más abajo la encuentra.
  def add(participant)
    @people << Person.new(participant)
  end

  # Las palabras del nombre completo, ordenadas, más la fecha: la misma persona escrita de otra manera da la
  # misma llave. La carga la usa para ver si alguien viene dos veces en el archivo.
  def self.key(first_name, last_name, birth_date)
    tokens = Person.words("#{first_name} #{last_name}")
    [ tokens.sort.join(" "), birth_date ] if tokens.any?
  end

  private
    def tiers(row)
      dated = row.birth_date ? @people.select { |person| person.birth_date == row.birth_date } : []
      [
        [ "cédula", row.document ? @people.select { |person| person.document == row.document } : [] ],
        [ "nombre y fecha de nacimiento", dated.select { |person| person.tokens == row.tokens } ],
        [ "fecha de nacimiento y nombre parecido", dated.select { |person| similar?(person, row) } ],
        [ "nombre (la ficha no tiene fecha de nacimiento)",
          @people.select { |person| person.birth_date.nil? && person.tokens == row.tokens } ]
      ].map { |reason, people| [ reason, people.uniq(&:id) ] }
    end

    def similar?(person, row)
      return false unless person.tokens.intersect?(row.first_tokens) && person.tokens.intersect?(row.last_tokens)

      person.tokens.subset?(row.tokens) || row.tokens.subset?(person.tokens)
    end

    class Person
      attr_reader :participant, :tokens, :first_tokens, :last_tokens, :birth_date, :document

      def self.words(text)
        Set.new(ImportRowEvaluator.normalize(text).gsub(/[^a-z0-9]+/, " ").split)
      end

      def self.from_values(first_name:, last_name:, birth_date:, identity_document:)
        new(Struct.new(:id, :first_name, :last_name, :birth_date, :identity_document).new(nil, first_name, last_name, birth_date, identity_document))
      end

      def initialize(participant)
        @participant = participant
        @first_tokens = self.class.words(participant.first_name)
        @last_tokens = self.class.words(participant.last_name)
        @tokens = @first_tokens | @last_tokens
        @birth_date = participant.birth_date
        @document = participant.identity_document.to_s.upcase.gsub(/[^0-9A-Z]/, "").presence
      end

      def id = participant.id
    end
end
