class CompanyPlanner
  MODES = %w[pendientes todos].freeze
  TARGET_SIZE = 20
  TRIALS = 6
  PASSES = 8
  REACH = 5
  OVER_FAIR_SHARE = 40
  COUNSELOR_WARD = 200
  AGE_OUTSIDE = 1_000

  W = CompanySuggester

  ORDERS = %w[asc desc].freeze

  Member = Struct.new(:id, :name, :age, :birth_date, :gender, :ward, :company_id, keyword_init: true)

  class Bucket
    attr_reader :company, :number, :counselor_wards, :members, :fair_share

    def initialize(company: nil, number: nil, counselor_wards: [], members: [], fair_share: {})
      @company = company
      @number = company&.number || number
      @counselor_wards = counselor_wards
      @members = members
      @fair_share = fair_share
    end

    def new? = company.nil?
    def name = company&.name || "Compañía #{number}"
    def size = members.size
    def women = members.count { |member| member.gender == "M" }
    def men = members.count { |member| member.gender == "H" }

    def age_range
      ages = members.filter_map(&:age)
      ages.empty? ? nil : ages.minmax
    end

    def top_ward
      members.filter_map(&:ward).tally.select { |_, count| count > 1 }.max_by { |ward, count| [ count, ward ] }
    end

    def counselor_ward_conflicts
      members.count { |member| member.ward && counselor_wards.include?(member.ward) }
    end

    def cost = CompanyPlanner.cost(members, counselor_wards, fair_share: fair_share)
  end

  class Plan
    attr_reader :mode, :seed, :order, :buckets, :placed, :unplaced, :warnings

    def initialize(mode:, seed:, buckets:, placed:, unplaced:, warnings:, order: "asc")
      @mode = mode
      @seed = seed
      @order = order
      @buckets = buckets
      @placed = placed
      @unplaced = unplaced
      @warnings = warnings
    end

    def score = @score ||= buckets.sum(&:cost)
    def placed_count = placed.size
    def new_companies = buckets.select(&:new?)
    def top_ward
      buckets.filter_map { |bucket| bucket.top_ward&.then { |ward, count| [ ward, count, bucket ] } }.max_by { |_, count, _| count }
    end
    def counselor_ward_conflicts = buckets.sum(&:counselor_ward_conflicts)

    def moves
      @moves ||= buckets.flat_map { |bucket| bucket.members.map { |member| [ member, bucket ] } }
                        .reject { |member, bucket| bucket.company && member.company_id == bucket.company.id }
    end

    def apply!
      now = Time.current
      Participant.transaction do
        ids = buckets.to_h { |bucket| [ bucket, bucket.company&.id || Company.create!(number: bucket.number).id ] }
        # Con las compañías rehechas, la que dejó quien no asistirá ya no es la suya.
        Participant.unscoped.where.not(left_company_id: nil).update_all(left_company_id: nil) if mode == "todos"
        moves.group_by(&:last).sum do |bucket, pairs|
          Participant.joven.where(id: pairs.map { |member, _| member.id }).update_all(company_id: ids[bucket], updated_at: now)
        end
      end
    end
  end

  def self.cost(members, counselor_wards, target: nil, fair_share: {})
    ages = members.filter_map(&:age).sort
    age = 0
    if ages.any?
      middle = ages[ages.size / 2]
      age = ages.sum { |value| (value - middle).abs } * W::AGE_FROM_MIDDLE + [ ages.last - ages.first - 1, 0 ].max * AGE_OUTSIDE
    end
    women = members.count { |member| member.gender == "M" }
    gender = (women - (members.size - women)).abs * W::GENDER_GAP
    tally = members.filter_map(&:ward).tally
    wards = tally.values.sum { |count| count * (count - 1) / 2 } * W::SAME_WARD
    wards += tally.sum { |ward, count| [ count - fair_share.fetch(ward, count), 0 ].max } * OVER_FAIR_SHARE
    counselors = members.count { |member| member.ward && counselor_wards.include?(member.ward) } * COUNSELOR_WARD
    size = target ? (members.size - target).abs * W::SIZE : 0
    age + gender + wards + counselors + size
  end

  def self.jovenes
    Participant.joven.coming.order(:birth_date, :last_name, :first_name, :id)
               .select(:id, :first_name, :last_name, :birth_date, :age, :gender, :ward, :company_id).to_a
  end

  def self.fingerprint
    jovenes = self.jovenes.map { |joven| [ joven.id, joven.company_id, joven.birth_date, joven.age, joven.gender, joven.ward ] }
    companies = Company.order(:id).pluck(:id, :number)
    counselors = Membership.where(associable_type: "Company", role: "consejero").joins(:participant)
                           .order(:associable_id, :participant_id).pluck(:associable_id, "participants.ward")
    Digest::SHA256.hexdigest([ jovenes, companies, counselors ].to_json)[0, 16]
  end

  def self.default_company_count
    Company.any? ? Company.count : [ (Participant.joven.coming.count / TARGET_SIZE.to_f).ceil, 1 ].max
  end

  def initialize(mode: "pendientes", seed: nil, companies: nil, order: "asc")
    @mode = MODES.include?(mode.to_s) ? mode.to_s : "pendientes"
    @order = ORDERS.include?(order.to_s) ? order.to_s : "asc"
    @seed = seed&.to_i
    @company_count = companies.to_i.positive? ? companies.to_i : nil
  end

  def call
    @members = self.class.jovenes.map do |joven|
      Member.new(id: joven.id, name: joven.full_name, age: joven.age, birth_date: joven.birth_date, gender: joven.gender, ward: joven.ward, company_id: joven.company_id)
    end
    @companies = Company.by_number.to_a
    @counselor_wards = Membership.where(associable_type: "Company", role: "consejero").joins(:participant)
                                 .pluck(:associable_id, "participants.ward").each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(company_id, ward), map|
      map[company_id] << ward if ward
    end
    @mode == "todos" ? rebuild : fill
  end

  private
    def random(index = 0)
      Random.new((@seed || 0) * 1_000 + index)
    end

    def fill
      return empty_plan("Todavía no hay compañías: créalas o usa «Rehacer todo».") if @companies.empty?

      pending = @members.select { |member| member.company_id.nil? }
      cap = (@members.size / @companies.size.to_f).ceil
      fair = fair_share(@companies)
      attempts = Array.new(TRIALS) do |index|
        buckets = @companies.map do |company|
          Bucket.new(company: company, counselor_wards: @counselor_wards[company.id], fair_share: fair,
                     members: @members.select { |member| member.company_id == company.id })
        end
        order = @seed.nil? && index.zero? ? pending : pending.shuffle(random: random(index))
        order.each { |member| best_bucket(buckets, member, cap).members << member }
        buckets
      end
      buckets = attempts.min_by { |candidate| candidate.sum(&:cost) }
      Plan.new(mode: @mode, seed: @seed, order: @order, buckets: buckets, placed: pending, unplaced: [], warnings: [])
    end

    def best_bucket(buckets, member, cap)
      open = buckets.select { |bucket| bucket.size < cap }
      open = buckets.select { |bucket| bucket.size == buckets.map(&:size).min } if open.empty?
      open.min_by do |bucket|
        delta = self.class.cost(bucket.members + [ member ], bucket.counselor_wards, fair_share: bucket.fair_share) - bucket.cost
        delta += W::AGE_UNKNOWN if bucket.members.none?(&:age) && member.age
        [ delta + bucket.size * W::SIZE, bucket.number || 0 ]
      end
    end

    def rebuild
      count = @company_count || self.class.default_company_count
      warnings = []
      kept = @companies.first(count)
      last_number = @companies.filter_map(&:number).max || 0
      left_empty = @companies.drop(count)
      warnings << "#{left_empty.map(&:name).to_sentence(two_words_connector: " y ", last_word_connector: " y ")} " \
                  "#{left_empty.one? ? "queda" : "quedan"} sin jóvenes." if left_empty.any?

      middle = @members.filter_map(&:age).sort.then { |ages| ages[ages.size / 2] }
      women = @members.select { |member| member.gender == "M" }
      men = @members.select { |member| member.gender == "H" }
      others = @members - women - men
      fair = fair_share(kept, count)
      attempts = Array.new(TRIALS) do |index|
        buckets = kept.map { |company| Bucket.new(company: company, counselor_wards: @counselor_wards[company.id], members: [], fair_share: fair) }
        buckets += (1..(count - kept.size)).map { |offset| Bucket.new(number: last_number + offset, members: [], fair_share: fair) } if count > kept.size
        ordered = @order == "desc" ? buckets.reverse : buckets
        rng = random(index)
        shuffle = !@seed.nil? || index.positive?
        deal(women, ordered, middle, rng, shuffle, larger_first: true)
        deal(men, ordered, middle, rng, shuffle, larger_first: false)
        deal(others, ordered, middle, rng, shuffle, larger_first: true) if others.any?
        improve(ordered, rng, shuffle)
        buckets
      end
      buckets = attempts.min_by { |candidate| candidate.sum(&:cost) }
      Plan.new(mode: @mode, seed: @seed, order: @order, buckets: buckets, placed: @members, unplaced: [], warnings: warnings)
    end

    def fair_share(companies, count = companies.size)
      @members.filter_map(&:ward).tally.to_h do |ward, total|
        open = count - companies.count { |company| @counselor_wards[company.id].include?(ward) }
        [ ward, (total / [ open, 1 ].max.to_f).ceil ]
      end
    end

    def deal(members, buckets, middle, rng, shuffle, larger_first:)
      sorted = members.sort_by do |member|
        [ member.age || middle || 0, -(member.birth_date&.jd || 0), (shuffle ? rng.rand : 0), member.name ]
      end
      base, extra = sorted.size.divmod(buckets.size)
      sizes = Array.new(buckets.size) { |index| base + ((larger_first ? index < extra : index >= buckets.size - extra) ? 1 : 0) }
      buckets.zip(sizes).each { |bucket, size| bucket.members.concat(sorted.shift(size)) }
    end

    # El costo se calcula por diferencia (Tally): son cientos de miles de pruebas.
    def improve(buckets, rng, shuffle)
      tallies = buckets.to_h { |bucket| [ bucket, Tally.new(bucket) ] }
      PASSES.times do
        swapped = false
        pairs = (0...buckets.size).flat_map { |index| (1..REACH).filter_map { |step| [ index, index + step ] if index + step < buckets.size } }
        pairs.shuffle!(random: rng) if shuffle
        pairs.each do |first, second|
          left, right = tallies[buckets[first]], tallies[buckets[second]]
          left.bucket.members.dup.each do |a|
            b = right.bucket.members.find { |other| other.gender == a.gender && left.gain(a, other) + right.gain(other, a) < 0 }
            next unless b

            left.swap(a, b)
            right.swap(b, a)
            swapped = true
          end
        end
        break unless swapped
      end
    end

    class Tally
      attr_reader :bucket

      def initialize(bucket)
        @bucket = bucket
        @wards = bucket.members.filter_map(&:ward).tally
        @ages = bucket.members.filter_map(&:age).tally
        ages = bucket.members.filter_map(&:age).sort
        @middle = ages[ages.size / 2]
        @counselors = bucket.counselor_wards
        @fair_share = bucket.fair_share
      end

      def gain(out, into)
        return 0 if out.ward == into.ward && out.age == into.age

        ward_gain(out, into) + counselor_gain(out, into) + age_gain(out, into)
      end

      def swap(out, into)
        @bucket.members[@bucket.members.index(out)] = into
        bump(@wards, out.ward, -1)
        bump(@wards, into.ward, 1)
        bump(@ages, out.age, -1)
        bump(@ages, into.age, 1)
      end

      private
        W = CompanySuggester

        def ward_gain(out, into)
          return 0 if out.ward == into.ward

          gone = out.ward ? @wards.fetch(out.ward, 0) - 1 : 0
          added = into.ward ? @wards.fetch(into.ward, 0) : 0
          (added - gone) * W::SAME_WARD + (over(into.ward, added + 1) - over(into.ward, added) +
                                           over(out.ward, gone) - over(out.ward, gone + 1)) * OVER_FAIR_SHARE
        end

        def over(ward, count)
          ward ? [ count - @fair_share.fetch(ward, count), 0 ].max : 0
        end

        def counselor_gain(out, into)
          ((@counselors.include?(into.ward) ? 1 : 0) - (@counselors.include?(out.ward) ? 1 : 0)) * COUNSELOR_WARD
        end

        def age_gain(out, into)
          return 0 if @middle.nil? || out.age == into.age

          distance = ->(age) { age ? (age - @middle).abs : 0 }
          (distance.(into.age) - distance.(out.age)) * W::AGE_FROM_MIDDLE + (spread_after(out.age, into.age) - spread_after(nil, nil)) * AGE_OUTSIDE
        end

        def spread_after(gone, added)
          ages = @ages.dup
          bump(ages, gone, -1)
          bump(ages, added, 1)
          ages.empty? ? 0 : [ ages.keys.max - ages.keys.min - 1, 0 ].max
        end

        def bump(tally, key, step)
          return if key.nil?

          tally[key] = tally.fetch(key, 0) + step
          tally.delete(key) if tally[key].zero?
        end
    end

    def empty_plan(warning)
      Plan.new(mode: @mode, seed: @seed, order: @order, buckets: [], placed: [], unplaced: @members.select { |member| member.company_id.nil? }, warnings: [ warning ])
    end
end
