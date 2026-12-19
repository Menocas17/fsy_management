# El ordenamiento de cuartos: arma una propuesta sin guardar nada (RoomPlan la aplica). Las reglas:
#
# - Mujeres primero, después hombres, cada quien en sus pasillos (Hallway#gender, o los decide el ordenamiento
#   en el orden del hotel: los primeros para mujeres hasta que quepan, los siguientes para hombres).
# - Cada pasillo con jóvenes lleva un cuarto de consejeras (o consejeros) en su inicio, y un pasillo largo otro
#   al final. Jóvenes solo con jóvenes: nunca un adulto en su cuarto, y nunca un joven solo.
# - Las jóvenes de una misma compañía van juntas en cuartos seguidos; se mezclan dos compañías en un cuarto
#   solo cuando sobran cuartos enteros en el hotel; si está justo, los cuartos se llenan aunque se mezclen
#   compañías, para que alcance para todos.
# - Primero, el matrimonio director y el de logística, cada uno en su cuarto (los apartados, Room#purpose, o el
#   más chico libre al final del hotel): nunca se quedan sin cuarto por los demás.
# - Los cuartos de staff de cada género se calculan para todos sus adultos (consejeros, coordinación, auxiliares,
#   consejeros asistentes y logística), que pueden dormir juntos: coordinación va junta, en sus cuartos apartados
#   si los hay; cada consejera, en el cuarto de staff del pasillo donde está la mayoría de su compañía, y las
#   camas que sobren las llenan los demás adultos de su género, para no dejar cuartos de staff a medias.
# - Si los hombres no caben en sus pasillos, toman los últimos cuartos de un pasillo de mujeres (y al revés): sus
#   jóvenes van en el extremo del pasillo, siempre a la par de un cuarto de staff de su mismo género que los
#   separa del resto (si ahí estaba el cuarto de staff del pasillo, se corre hacia adentro). Se avisa en la
#   propuesta, porque es lo que más se intenta evitar.
# - Si no alcanzan las camas, los jóvenes van primero: se queda sin cuarto el staff, con el aviso de cuántas faltan.
# - Entra todo el mundo: lo que diga hoy cada ficha (aunque sea un cuarto escrito a mano) se reemplaza.
#
# «Reordenar» es otra semilla: cambia el orden de las compañías y de cada quien dentro de ellas. Cada semilla
# prueba TRIALS órdenes y se queda con el mejor (Plan#score); la misma semilla da siempre la misma propuesta.
class RoomPlanner
  TRIALS = 12
  # Un pasillo con menos cuartos que esto (C3, D5) no lleva cuarto de staff propio: es un anexo del anterior.
  STAFF_ROOM_FROM = 3
  GENDERS = %w[M H].freeze
  COUNSELOR_ROLES = %w[consejero].freeze
  COORDINATION_ROLES = %w[coordinador auxiliar consejero_asistente].freeze
  LOGISTICS_ROLES = %w[logistica].freeze
  # Los adultos que comparten los cuartos de staff de su género.
  ADULT_ROLES = (COUNSELOR_ROLES + COORDINATION_ROLES + LOGISTICS_ROLES).freeze
  COUPLES = { direccion: "director", logistica: "director_logistica" }.freeze
  # El ordenamiento acomoda a todos los roles, sin excepción.
  PLANNED_ROLES = Participant.rols.keys.freeze

  # Un cuarto de la propuesta. kind: :jovenes, :consejeros, :coordinacion, :direccion o :logistica.
  Slot = Struct.new(:room, :hallway, :kind, :gender, :occupants, :spill, keyword_init: true) do
    def free = room.capacity - occupants.size
    def companies = occupants.map(&:company_id).uniq
    def mixed? = kind == :jovenes && companies.size > 1
    def lone? = kind == :jovenes && occupants.size == 1
  end

  class Plan
    attr_reader :seed, :slots, :unplaced, :warnings, :arrived_only

    def initialize(seed:, slots:, unplaced:, warnings:, arrived_only:)
      @seed = seed
      @slots = slots
      @unplaced = unplaced
      @warnings = warnings
      @arrived_only = arrived_only
    end

    # El número de cuarto de cada persona ubicada.
    def assignments
      @assignments ||= slots.values.each_with_object({}) do |slot, map|
        slot.occupants.each { |person| map[person.id] = slot.room.number }
      end
    end

    def slot_for(room) = slots[room.id]
    def placed_count = assignments.size
    def rooms_used = slots.size
    def mixed_rooms = slots.values.count(&:mixed?)
    def lone_rooms = slots.values.count(&:lone?)
    def spill_rooms = slots.values.count(&:spill)
    def jovenes_slots = slots.values.select { |slot| slot.kind == :jovenes }

    # Compañías cuyas jóvenes (o jóvenes) quedaron repartidas en más de un pasillo.
    def split_companies
      jovenes_slots.flat_map { |slot| slot.occupants.map { |person| [ person.company_id, slot.gender, slot.hallway.id ] } }
                   .uniq.group_by { |company_id, gender, _| [ company_id, gender ] }
                   .count { |(company_id, _), halls| company_id && halls.size > 1 }
    end

    # Guarda la propuesta en las fichas (participants.room). Quien no quedó ubicado (o, con «solo llegados»,
    # el joven que todavía no llegó) queda sin cuarto: no sobrevive ningún cuarto escrito a mano.
    # Devuelve cuántas fichas cambiaron.
    def apply!
      now = Time.current
      Participant.transaction do
        changed = Participant.where.not(id: assignments.keys).where.not(room: [ nil, "" ]).update_all(room: nil, updated_at: now)
        assignments.group_by(&:last).each do |number, pairs|
          changed += Participant.where(id: pairs.map(&:first)).where("room IS DISTINCT FROM ?", number)
                                .update_all(room: number, updated_at: now)
        end
        changed
      end
    end

    # Menos es mejor: lo prohibido pesa más que lo que se intenta evitar, y al final, usar menos cuartos. Un joven
    # sin cuarto pesa más que un adulto: el staff se acomoda a mano más fácil.
    def score
      @score ||= unplaced.sum { |person, _| person.joven? ? 20_000 : 10_000 } + lone_rooms * 1_000 + spill_rooms * 100 + mixed_rooms * 10 +
                 split_companies * 4 + rooms_used
    end
  end

  # La gente que entra al ordenamiento: todos los jóvenes (o solo los que ya llegaron) y el staff que se acomoda.
  def self.people(arrived_only: false)
    jovenes = Participant.joven
    jovenes = jovenes.where(id: Checkin.select(:participant_id)) if arrived_only
    staff = Participant.where(rol: PLANNED_ROLES - [ "joven" ])
    jovenes.or(staff).where.not(gender: nil).includes(:company).order(:first_name, :last_name, :id).to_a
  end

  # Lo mismo que leyó el ordenamiento, resumido: si cambia entre la vista previa y aplicarla, se vuelve a mostrar.
  def self.fingerprint(arrived_only: false)
    people = self.people(arrived_only: arrived_only).map { |person| [ person.id, person.rol, person.gender, person.company_id ] }
    rooms = Room.order(:id).pluck(:id, :hallway_id, :capacity, :purpose, :position)
    halls = Hallway.order(:id).pluck(:id, :gender, :long, :position)
    Digest::SHA256.hexdigest([ people, rooms, halls ].to_json)[0, 16]
  end

  def initialize(seed: nil, arrived_only: false, hallways: nil, people: nil)
    @seed = seed&.to_i
    @arrived_only = arrived_only
    @hallways = hallways || Hallway.ordered.includes(:rooms).to_a
    @people = people || self.class.people(arrived_only: arrived_only)
  end

  def call
    random = Random.new(@seed || 0)
    attempts = Array.new(TRIALS) do |index|
      # La primera vez (sin semilla), el primer intento va en el orden natural: compañía 1, 2, 3…
      Attempt.new(hallways: @hallways, people: @people, random: Random.new(random.rand(2**31)),
                  shuffle: !(@seed.nil? && index.zero?)).run
    end
    best = attempts.min_by { |attempt| attempt[:plan_score] }
    Plan.new(seed: @seed, slots: best[:slots], unplaced: best[:unplaced], warnings: best[:warnings], arrived_only: @arrived_only)
  end

  # Un intento con un orden: reparte a todos y deja cuánto vale (plan_score).
  class Attempt
    def initialize(hallways:, people:, random:, shuffle:)
      @hallways = hallways
      @hall_by_id = hallways.index_by(&:id)
      @room_order = hallways.flat_map(&:rooms).each_with_index.to_h { |room, index| [ room.id, index ] }
      @people = people
      @by_gender = people.group_by { |person| [ person.joven? ? :joven : person.rol, person.gender ] }
      @adults = GENDERS.to_h { |gender| [ gender, people.select { |person| ADULT_ROLES.include?(person.rol) && person.gender == gender } ] }
      @random = random
      @shuffle = shuffle
      @slots = {}
      @spill_staff = []
      @unplaced = []
      @warnings = []
    end

    def run
      plan_couples
      GENDERS.each { |gender| seat_marked(gender) }
      halls_by_gender = allocate_hallways
      @spare_rooms = spare_rooms
      GENDERS.each { |gender| plan_gender(gender, halls_by_gender) }
      GENDERS.each { |gender| seat_leftover_adults(gender, halls_by_gender) }
      label_adult_rooms
      plan = Plan.new(seed: nil, slots: @slots, unplaced: @unplaced, warnings: @warnings, arrived_only: false)
      { slots: @slots, unplaced: @unplaced, warnings: @warnings, plan_score: plan.score }
    end

    private
      def jovenes(gender) = @by_gender.fetch([ :joven, gender ], [])
      def taken?(room) = @slots.key?(room.id)
      def adult_slot?(slot) = !%i[jovenes direccion logistica].include?(slot.kind)
      def gender_word(gender, staff: false) = staff ? (gender == "M" ? "el staff (mujeres)" : "el staff (hombres)") : (gender == "M" ? "mujeres" : "hombres")

      # Los cuartos que el ordenamiento usa para jóvenes y consejeros: ni apartados ni fuera de uso.
      def general_rooms(hall) = (@general_rooms ||= {})[hall.id] ||= hall.rooms.select(&:purpose_auto?)

      def shuffled(list)
        @shuffle ? list.shuffle(random: @random) : list
      end

      # Los pasillos de cada género: los fijos a mano, y los automáticos en orden del hotel, primero a las mujeres
      # hasta que les quepan sus jóvenes y su staff, y después a los hombres. Los que sobran quedan de reserva (:spare).
      def allocate_hallways
        result = { "M" => [], "H" => [], spare: [] }
        @hallways.each { |hall| result[hall.gender] << hall if hall.gender }
        deficit = GENDERS.to_h { |gender| [ gender, jovenes(gender).size + @adults[gender].size - result[gender].sum { |hall| hall_beds(hall) } ] }
        @hallways.reject(&:gender).each do |hall|
          gender = GENDERS.find { |candidate| deficit[candidate].positive? }
          if gender
            result[gender] << hall
            deficit[gender] -= hall_beds(hall)
          else
            result[:spare] << hall
          end
        end
        result
      end

      # Las camas libres de un pasillo, para jóvenes o staff.
      def hall_beds(hall) = general_rooms(hall).reject { |room| taken?(room) }.sum(&:capacity)

      # Cuántos cuartos enteros sobran en el hotel después de los que necesitan, como mínimo, los jóvenes y el
      # staff de cada género. Si no sobra ninguno, los cuartos de jóvenes se llenan aunque se mezclen compañías.
      def spare_rooms
        free = @hallways.flat_map { |hall| general_rooms(hall) }.reject { |room| taken?(room) }
        return 0 if free.empty?

        size = free.sum(&:capacity).fdiv(free.size)
        needed = GENDERS.sum { |gender| jovenes(gender).size.fdiv(size).ceil + @adults[gender].size.fdiv(size).ceil }
        free.size - needed
      end

      # Camas para jóvenes de un pasillo, sin su cuarto de staff (dos si es largo) ni los cuartos de una cama.
      def youth_capacity(hall)
        rooms = general_rooms(hall).reject { |room| taken?(room) }
        staff = rooms.size >= STAFF_ROOM_FROM ? [ rooms.first, (rooms.last if hall.long?) ].uniq.compact : []
        (rooms - staff).select { |room| room.capacity >= 2 }.sum(&:capacity)
      end

      def plan_gender(gender, halls_by_gender)
        youth = jovenes(gender)
        staff = @adults[gender]
        return if youth.empty? && staff.empty?

        halls = halls_by_gender[gender]
        # Si sus pasillos no alcanzan, se suman los de reserva antes de tocar los del otro género.
        halls += halls_by_gender[:spare].shift(1) while short?(halls, youth.size, staff.size) && halls_by_gender[:spare].any?
        halls_by_gender[gender] = halls
        active, staff_rooms, youth_rooms = choose_rooms(halls, youth.size, staff.size)

        spill = []
        missing = youth.size - youth_rooms.sum(&:capacity)
        if missing.positive?
          convertible = (staff_rooms - @hall_staff_rooms).reverse + (staff_rooms & @hall_staff_rooms).reverse
          spill, spill_staff = spill_rooms(gender, halls_by_gender, missing, staff.any? ? convertible : nil)
          # Cada cuarto de staff junto a los jóvenes en el pasillo ajeno reemplaza a uno de los suyos, que pasa a jóvenes.
          spill_staff.each do |room|
            own = (staff_rooms - @hall_staff_rooms).last || staff_rooms.last
            staff_rooms.delete(own)
            youth_rooms << own if own && own.capacity >= 2
            staff_rooms << room
            @hall_staff_rooms << room
            @spill_staff << room
          end
          youth_rooms += spill
          missing = youth.size - youth_rooms.sum(&:capacity)
        end
        # Sin más cuartos en ningún lado, los jóvenes van primero: el staff que no quepa se acomoda después en
        # lo que quede, o queda avisado.
        while missing.positive? && staff_rooms.size > 1
          room = staff_rooms.pop
          next if room.capacity < 2

          youth_rooms << room
          missing -= room.capacity
        end

        pour(youth, youth_rooms, gender, active, spill)
        fix_lone(gender)
        seat_adults(staff, staff_rooms, gender, active)

        kinds = @slots.values.group_by(&:hallway).transform_values { |slots| slots.map(&:kind) }
        active.each do |hall|
          next if general_rooms(hall).size < STAFF_ROOM_FROM
          next if kinds.fetch(hall, []).any? { |kind| kind != :jovenes } || !kinds.fetch(hall, []).include?(:jovenes)

          @warnings << "El pasillo #{hall.name} no tiene cuarto de #{gender == "M" ? "consejeras" : "consejeros"}: no alcanzan para todos los pasillos."
        end
      end

      def short?(halls, youth, staff)
        _, staff_rooms, youth_rooms = choose_rooms(halls, youth, staff)
        youth_rooms.sum(&:capacity) < youth || (staff.positive? && staff_rooms.empty?)
      end

      # Los pasillos que hacen falta (en orden) y, en ellos, los cuartos de staff y los de jóvenes.
      def choose_rooms(halls, youth, staff)
        active = []
        capacity = 0
        halls.each do |hall|
          break if active.any? && capacity >= youth

          active << hall
          capacity += youth_capacity(hall)
        end
        # Si los consejeros ocupan más cuartos de los previstos, hace falta un pasillo más.
        loop do
          staff_rooms, youth_rooms = split_rooms(active, staff)
          return [ active, staff_rooms, youth_rooms ] if youth_rooms.sum(&:capacity) >= youth || active.size >= halls.size

          active << halls[active.size]
        end
      end

      # Un cuarto de staff al inicio de cada pasillo, otro al final de los largos (mientras alcancen los
      # consejeros, uno por cuarto como mínimo), y más si no caben. El resto, para jóvenes.
      def split_rooms(active, staff)
        free = active.to_h { |hall| [ hall, general_rooms(hall).reject { |room| taken?(room) } ] }
        with_staff = active.select { |hall| general_rooms(hall).size >= STAFF_ROOM_FROM }
        candidates = with_staff.filter_map { |hall| free[hall].first } +
                     with_staff.select(&:long?).filter_map { |hall| free[hall].last if free[hall].size > 2 }
        staff_rooms = candidates.first(staff)
        @hall_staff_rooms = staff_rooms.dup
        extra = active.flat_map { |hall| free[hall] }.reject { |room| staff_rooms.include?(room) }
        staff_rooms << extra.shift while staff_rooms.sum(&:capacity) < staff && extra.any?
        youth_rooms = active.flat_map { |hall| free[hall] }.reject { |room| staff_rooms.include?(room) || room.capacity < 2 }
        [ staff_rooms, youth_rooms ]
      end

      # Los cuartos que faltan, en el extremo final de los pasillos del otro género (empezando por el último): los
      # de jóvenes en la punta y, a su lado, hacia adentro, un cuarto para el staff de su género (with_staff). Si en
      # esa punta había un cuarto de staff del pasillo, se corre al cuarto libre más cercano hacia adentro; el
      # inicio de un pasillo nunca se toma. Devuelve [cuartos de jóvenes, cuartos de staff], en orden del hotel.
      # with_staff: los cuartos de staff propios que pueden pasar a jóvenes (cada cuarto de staff en el pasillo
      # ajeno libera uno, y sus camas cuentan); nil si ese género no tiene staff.
      def spill_rooms(gender, halls_by_gender, missing, with_staff)
        youth = []
        staff = []
        convertible = with_staff&.dup
        halls_by_gender[(GENDERS - [ gender ]).first].reverse_each do |hall|
          break unless missing.positive?

          rooms = general_rooms(hall)
          first = rooms.size >= STAFF_ROOM_FROM ? rooms.first : nil
          movable = ->(room) { (slot = @slots[room.id]).nil? || (adult_slot?(slot) && slot.gender != gender) }
          block = rooms.reverse.take_while { |room| room != first && movable.(room) }
          taken = []
          credit = convertible&.first&.capacity.to_i
          credit = 0 if credit < 2
          need = missing - credit
          block.each do |room|
            break unless need.positive?
            next if room.capacity < 2

            taken << room
            need -= room.capacity
          end
          next if taken.empty?

          beside = nil
          if convertible
            beside = block[block.index(taken.last) + 1]
            beside ||= taken.pop if taken.size >= 2
            next if beside.nil?
          end
          used = taken + [ beside ].compact
          next unless relocate_out(hall, used, block)

          missing -= taken.sum(&:capacity)
          if beside
            missing -= credit
            convertible.shift
            staff << beside
          end
          youth.concat(taken)
        end
        # La punta primero: si sobran camas, el cuarto que queda a medias es el de al lado del staff, nunca un hueco.
        [ youth, staff ]
      end

      # Corre los cuartos de staff del pasillo que estén en used a los cuartos libres más cercanos hacia adentro.
      # Si no hay dónde, no toca nada y devuelve false.
      def relocate_out(hall, used, block)
        moving = used.filter_map { |room| @slots[room.id] }
        return true if moving.empty?

        inner = used.map { |room| @room_order[room.id] }.min
        targets = general_rooms(hall).select { |room| @room_order[room.id] < inner && !taken?(room) && !used.include?(room) }
                                     .sort_by { |room| -@room_order[room.id] }
        pairs = moving.map { |slot| [ slot, targets.find { |room| room.capacity >= slot.occupants.size }.tap { |room| targets.delete(room) } ] }
        return false if pairs.any? { |_, room| room.nil? }

        pairs.each do |slot, room|
          @slots.delete(slot.room.id)
          slot.room = room
          @slots[room.id] = slot
        end
        true
      end

      # Compañía por compañía, en cuartos seguidos. Si sobran camas, cada compañía va sola y repartida parejo, y
      # la siguiente empieza en un cuarto nuevo; si no, los cuartos se llenan y la siguiente completa el último.
      # Un sobrante de una persona nunca se deja: 5 en cuartos de 4 quedan 3 y 2.
      def pour(youth, rooms, gender, active, spill)
        groups = youth.group_by(&:company_id)
        order = groups.keys.sort_by { |id| [ id ? 0 : 1, company_number(groups[id]) ] }
        order = shuffled(order)
        slack = rooms.sum(&:capacity) - youth.size
        # Las camas de más solo sirven para no mezclar compañías si sobran cuartos enteros en el hotel; si no, se
        # llenan los cuartos y los que queden libres son para el staff o el otro género.
        unless rooms.empty?
          size = rooms.sum(&:capacity).fdiv(rooms.size)
          extra = [ @spare_rooms, 0 ].max
          slack = [ slack, ((youth.size.fdiv(size).ceil + extra) * size).floor - youth.size ].min
          @spare_rooms -= [ (rooms.size - youth.size.fdiv(size).ceil), extra ].min
        end
        index = 0
        current = nil

        order.each do |company_id|
          remaining = shuffled(groups[company_id])
          while remaining.any?
            if index >= rooms.size
              remaining.each { |person| @unplaced << [ person, "No hay camas libres para #{gender == "M" ? "mujeres" : "hombres"}" ] }
              remaining = []
              break
            end
            room = rooms[index]
            current ||= open_slot(room, :jovenes, gender, spill.include?(room))
            take = [ current.free, remaining.size ].min
            rooms_needed = remaining.size.fdiv(room.capacity).ceil
            if current.occupants.empty? && rooms_needed > 1 && slack >= rooms_needed * room.capacity - remaining.size
              # Si alcanzan las camas para que la compañía vaya sola, se reparte parejo: 9 en cuartos de 4 son 3, 3 y 3.
              take = remaining.size.fdiv(rooms_needed).ceil
            elsif remaining.size - take == 1 && take >= 2 && slack >= 1 && current.occupants.size + take - 1 >= 2
              take -= 1
            end
            current.occupants.concat(remaining.shift(take))

            if current.free.zero? || remaining.any?
              slack -= current.free
              index += 1
              current = nil
            elsif current.occupants.size >= 2 && slack >= current.free
              # La compañía terminó con el cuarto a medias: si sobran camas, se cierra para no mezclar.
              slack -= current.free
              index += 1
              current = nil
            end
          end
        end
      end

      def company_number(group)
        group.first.company&.number || 0
      end

      def open_slot(room, kind, gender, spill = false)
        hall = @hall_by_id[room.hallway_id]
        spill ||= @spill_staff.include?(room)
        @slots[room.id] = Slot.new(room: room, hallway: hall, kind: kind, gender: gender, occupants: [], spill: spill)
      end

      # Nadie duerme solo: pasa a un cuarto vecino con cama libre, o alguien de un cuarto de tres o más se le une.
      def fix_lone(gender)
        youth_slots = -> { @slots.values.select { |slot| slot.kind == :jovenes && slot.gender == gender } }
        youth_slots.call.select(&:lone?).each do |lone|
          next unless lone.lone?

          person = lone.occupants.first
          near = ->(slot) { [ slot.hallway == lone.hallway ? 0 : 1, slot.companies.include?(person.company_id) ? 0 : 1 ] }
          host = youth_slots.call.reject { |slot| slot.equal?(lone) || slot.free.zero? || slot.occupants.empty? }.min_by(&near)
          if host
            host.occupants << person
            @slots.delete(lone.room.id)
            next
          end

          donor = youth_slots.call.select { |slot| slot.occupants.size >= 3 }.min_by(&near)
          if donor
            moved = donor.occupants.find { |candidate| candidate.company_id == person.company_id } || donor.occupants.last
            donor.occupants.delete(moved)
            lone.occupants << moved
          else
            @warnings << "#{person.full_name} quedaría solo en el cuarto #{lone.room.number}: acomódalo a mano."
          end
        end
      end

      # Los adultos del género en sus cuartos de staff: coordinación junta (coordinador, auxiliares y asistentes) en
      # los cuartos que no son el de inicio o fin de un pasillo; después un consejero en cada cuarto de pasillo (el
      # que tenga más jóvenes de su compañía ahí), los demás consejeros donde esté su compañía, y logística en las
      # camas que queden. Quien no quepa se acomoda después (seat_leftover_adults).
      def seat_adults(staff, staff_rooms, gender, active)
        return if staff.empty?

        hall_counts = Hash.new { |hash, key| hash[key] = Hash.new(0) }
        @slots.each_value do |slot|
          next unless slot.kind == :jovenes && slot.gender == gender

          slot.occupants.each { |person| hall_counts[person.company_id][slot.hallway.id] += 1 }
        end
        affinity = ->(person, room) { person.company_id ? hall_counts[person.company_id][room.hallway_id] : 0 }

        counselors = shuffled(staff.select { |person| COUNSELOR_ROLES.include?(person.rol) })
        coordination = staff.select { |person| COORDINATION_ROLES.include?(person.rol) }.sort_by { |person| person.coordinador? ? 0 : 1 }
        logistics = shuffled(staff.select { |person| LOGISTICS_ROLES.include?(person.rol) })

        hall_rooms = staff_rooms & (@hall_staff_rooms || [])
        coordination_rooms = (staff_rooms - hall_rooms) + hall_rooms.reverse
        slots = staff_rooms.to_h { |room| [ room, open_slot(room, :consejeros, gender) ] }

        coordination_rooms.each do |room|
          break if coordination.empty?

          slots[room].kind = :coordinacion
          slots[room].occupants.concat(coordination.shift(room.capacity))
        end

        empty = slots.values.select { |slot| slot.occupants.empty? }
        counselors.product(empty).sort_by { |person, slot| -affinity.(person, slot.room) }.each do |person, slot|
          next if slot.occupants.any? || !counselors.include?(person)

          slot.occupants << person
          counselors.delete(person)
        end
        counselors.sort_by { |person| -(slots.values.map { |slot| affinity.(person, slot.room) }.max || 0) }.each do |person|
          slot = slots.values.select { |candidate| candidate.free.positive? }.max_by { |candidate| [ affinity.(person, candidate.room), -@room_order[candidate.room.id] ] }
          slot ? slot.occupants << person : (@waiting_adults[gender] << person)
        end

        rest = coordination + logistics
        slots.values.sort_by { |slot| [ slot.kind == :coordinacion ? 1 : 0, @room_order[slot.room.id] ] }.each do |slot|
          slot.occupants.concat(rest.shift(slot.free))
        end
        @waiting_adults[gender].concat(rest)
        slots.each_value { |slot| @slots.delete(slot.room.id) if slot.occupants.empty? }
      end

      # Los dos matrimonios, antes que nadie: su cuarto apartado o, si no hay, el más chico libre que los quepa,
      # al final del hotel (el inicio de cada pasillo es para el staff).
      def plan_couples
        COUPLES.each do |purpose, rol|
          people = @people.select { |person| person.rol == rol }
          next if people.empty?

          rooms = @hallways.flat_map(&:rooms).reject { |room| taken?(room) }
          room = rooms.select { |candidate| candidate.purpose == purpose.to_s }.min_by { |candidate| @room_order[candidate.id] } ||
                 rooms.select { |candidate| candidate.purpose_auto? && candidate.capacity >= people.size }
                      .min_by { |candidate| [ candidate.capacity, -@room_order[candidate.id] ] }
          label = purpose == :direccion ? "el matrimonio director" : "el matrimonio de logística"
          if room
            open_slot(room, purpose, nil).occupants.concat(people)
          else
            @warnings << "No quedó cuarto para #{label}: apártale uno en la configuración del hotel."
            people.each { |person| @unplaced << [ person, "Sin cuarto para #{label}" ] }
          end
        end
      end

      # Coordinación y logística, primero en los cuartos apartados para ellos (Room#purpose), si los hay.
      def seat_marked(gender)
        @waiting_adults ||= Hash.new { |hash, key| hash[key] = [] }
        { coordinacion: COORDINATION_ROLES, comite_logistica: LOGISTICS_ROLES }.each do |purpose, roles|
          group = @adults[gender].select { |person| roles.include?(person.rol) }.sort_by { |person| person.coordinador? ? 0 : 1 }
          @hallways.flat_map(&:rooms).select { |room| room.purpose == purpose.to_s && !taken?(room) }
                   .sort_by { |room| @room_order[room.id] }.each do |room|
            break if group.empty?

            seated = group.shift(room.capacity)
            open_slot(room, purpose, gender).occupants.concat(seated)
            @adults[gender] -= seated
          end
        end
      end

      # Los adultos que no cupieron en sus cuartos de staff: las camas libres de los cuartos de adultos de su
      # género (en orden del hotel), después cuartos libres (primero en sus pasillos, después en los de reserva y
      # al final en los del otro género, avisado), y si no queda nada, sin cuarto con el aviso de cuántas faltan.
      def seat_leftover_adults(gender, halls_by_gender)
        waiting = @waiting_adults[gender]
        return if waiting.empty?

        @slots.values.select { |slot| adult_slot?(slot) && slot.gender == gender && slot.free.positive? }
              .sort_by { |slot| @room_order[slot.room.id] }
              .each { |slot| slot.occupants.concat(waiting.shift(slot.free)) }

        own = halls_by_gender[gender].map(&:id)
        spare = halls_by_gender[:spare].map(&:id)
        free = @hallways.flat_map(&:rooms).select { |room| room.purpose_auto? && !taken?(room) }
                        .sort_by { |room| own.include?(room.hallway_id) ? [ 0, @room_order[room.id] ] : (spare.include?(room.hallway_id) ? [ 1, @room_order[room.id] ] : [ 2, -@room_order[room.id] ]) }
        free.each do |room|
          break if waiting.empty?

          other = !own.include?(room.hallway_id) && !spare.include?(room.hallway_id)
          slot = open_slot(room, :consejeros, gender, other)
          slot.occupants.concat(waiting.shift(room.capacity))
          push_to_end(slot) if other
        end
        return if waiting.empty?

        @warnings << "Faltan #{waiting.size} camas para #{gender_word(gender, staff: true)}: agrega cuartos o camas en la configuración del hotel."
        waiting.each { |person| @unplaced << [ person, "No quedan camas para #{gender_word(gender, staff: true)}" ] }
        waiting.clear
      end

      # Un cuarto en el pasillo del otro género va a la punta: cambia de lugar con los cuartos de staff del pasillo
      # que tenga más allá (del mismo tamaño), que quedan a su lado hacia adentro.
      def push_to_end(slot)
        rooms = general_rooms(slot.hallway)
        loop do
          following = rooms[rooms.index(slot.room) + 1] or break
          host = @slots[following.id]
          break unless host && adult_slot?(host) && host.gender != slot.gender && following.capacity == slot.room.capacity

          here = slot.room
          host.room = here
          slot.room = following
          @slots[here.id] = host
          @slots[following.id] = slot
        end
      end

      # Cada cuarto de adultos dice quién duerme ahí: solo consejeros, solo coordinación, solo logística o staff.
      def label_adult_rooms
        @slots.each_value do |slot|
          next unless adult_slot?(slot)

          roles = slot.occupants.map(&:rol).uniq
          slot.kind = if roles == [ "consejero" ] then :consejeros
          elsif (roles - COORDINATION_ROLES).empty? then :coordinacion
          elsif (roles - LOGISTICS_ROLES).empty? then :comite_logistica
          else :staff
          end
        end
      end
  end
end
