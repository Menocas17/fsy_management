class JovenMatcher
  Match = Struct.new(:participant, :candidates, :reason, keyword_init: true) do
    def found? = participant.present?
    def ambiguous? = candidates.size > 1
  end

  NONE = Match.new(participant: nil, candidates: [], reason: nil).freeze

  def initialize(scope = Participant.all)
    @people = scope.to_a.map { |participant| Person.new(participant) }
  end

  def match(first_name:, last_name:, birth_date:, identity_document: nil)
    row = Person.from_values(first_name:, last_name:, birth_date:, identity_document:)
    return NONE if row.tokens.empty? && row.document.nil?

    tiers(row).each do |reason, candidates|
      next if candidates.empty?

      return Match.new(participant: (candidates.first.participant if candidates.one?), candidates: candidates.map(&:participant), reason: reason)
    end
    NONE
  end

  def add(participant)
    @people << Person.new(participant)
  end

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
