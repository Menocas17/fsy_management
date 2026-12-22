class BishopDirectory
  Group = Struct.new(:name, :email, :people, keyword_init: true) do
    def key
      BishopDirectory.tokens(name).join(" ")
    end
  end

  def self.tokens(name)
    ImportRowEvaluator.normalize(PlaceName.bishop_name(name)).gsub(/[^a-z0-9 ]+/, " ").split
  end

  def self.same_name?(a, b)
    short, long = [ a, b ].sort_by(&:size)
    return short == long if short.size < 2
    return false unless short.first == long.first

    position = 0
    short.all? do |word|
      found = (position...long.size).find { |index| long[index] == word }
      position = found.to_i + 1
      found
    end
  end

  def initialize(people)
    @people = people.select { |person| PlaceName.bishop_name(person.bishop_name).present? }
  end

  def groups
    @groups ||= clusters.map do |members|
      names = members.map { |person| PlaceName.bishop_name(person.bishop_name) }
      emails = members.filter_map { |person| PlaceName.email(person.bishop_email) }
      Group.new(name: names.tally.max_by { |name, count| [ self.class.tokens(name).size, count, name ] }.first,
                email: emails.tally.max_by { |email, count| [ count, email ] }&.first,
                people: members)
    end.sort_by(&:key)
  end

  private
    def clusters
      parent = (0...@people.size).to_a
      find = ->(i) { parent[i] == i ? i : (parent[i] = find.(parent[i])) }
      union = ->(i, j) { parent[find.(i)] = find.(j) }

      tokens = @people.map { |person| self.class.tokens(person.bishop_name) }
      emails = @people.map { |person| PlaceName.email(person.bishop_email) }
      @people.each_index.group_by { |i| tokens[i] }.each_value { |same| same.each_cons(2) { |i, j| union.(i, j) } }
      @people.each_index.select { |i| emails[i] }.group_by { |i| emails[i] }.each_value { |same| same.each_cons(2) { |i, j| union.(i, j) } }
      distinct = tokens.each_with_index.uniq { |words, _| words }
      distinct.combination(2) { |(a, i), (b, j)| union.(i, j) if self.class.same_name?(a, b) }

      @people.each_index.group_by { |i| find.(i) }.values.map { |indexes| indexes.map { @people[_1] } }
    end
end
