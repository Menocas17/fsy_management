class RoomCondition < ApplicationRecord
  LAST_NUMBER_KEY = "condiciones_cuartos_ultimo_numero"
  MAX_LINES = 6
  NEAR_PLACE_DISTANCE = 240

  Field = Data.define(:key, :label, :type, :op_labels) do
    def initialize(key:, label:, type:, op_labels: {})
      super
    end
  end

  NUMBER_OPS = {
    "igual" => "igual a", "distinto" => "distinto de", "mayor" => "mayor que", "menor" => "menor que",
    "desde" => "desde", "hasta" => "hasta", "entre" => "entre"
  }.freeze
  CHOICE_OPS = { "es_uno_de" => "es", "no_es" => "no es" }.freeze
  OPS = { number: NUMBER_OPS, choice: CHOICE_OPS, list: CHOICE_OPS }.freeze

  PERSON_FIELDS = [
    Field.new(key: "rol", label: "Rol", type: :choice),
    Field.new(key: "genero", label: "Género", type: :choice),
    Field.new(key: "edad", label: "Edad", type: :number),
    Field.new(key: "compania", label: "Compañía (número)", type: :number),
    Field.new(key: "estaca", label: "Estaca", type: :choice),
    Field.new(key: "barrio", label: "Barrio", type: :choice),
    Field.new(key: "llego", label: "Ya llegó al evento", type: :choice),
    Field.new(key: "condicion", label: "Condición médica crítica", type: :choice,
              op_labels: { "es_uno_de" => "tiene", "no_es" => "no tiene" })
  ].index_by(&:key).freeze

  PLACE_FIELDS = [
    Field.new(key: "pasillo", label: "Pasillo", type: :choice),
    Field.new(key: "genero_pasillo", label: "Pasillo de", type: :choice),
    Field.new(key: "cuarto", label: "Cuarto", type: :list),
    Field.new(key: "capacidad", label: "Camas del cuarto", type: :number),
    Field.new(key: "posicion", label: "Cuarto n.º desde el inicio del pasillo", type: :number),
    Field.new(key: "posicion_final", label: "Cuarto n.º desde el final del pasillo", type: :number),
    Field.new(key: "distancia_staff", label: "Distancia al staff (en cuartos)", type: :number),
    Field.new(key: "cerca_de", label: "Cerca de", type: :choice, op_labels: { "es_uno_de" => "está", "no_es" => "no está" })
  ].index_by(&:key).freeze

  GROUP_FIELDS = {
    "barrio" => "del mismo barrio", "estaca" => "de la misma estaca", "compania" => "de la misma compañía", "edad" => "años de diferencia de edad"
  }.freeze
  SCOPES = { "cuarto" => "cuarto", "pasillo" => "pasillo" }.freeze
  KIND_LABELS = { "lugar" => "Dónde dormir", "grupo" => "En el cuarto", "roles" => "Entre roles" }.freeze
  KIND_HINTS = {
    "lugar" => "Manda a ciertas personas a ciertos pasillos o cuartos, o las aleja de ellos.",
    "grupo" => "Pone un límite a quiénes comparten un mismo cuarto.",
    "roles" => "Qué roles no deben dormir juntos. Cuando el staff conserva su cuarto, solo cuenta para quienes se ordenan."
  }.freeze
  KIND_ICONS = { "lugar" => "map-pin", "grupo" => "users", "roles" => "user-x" }.freeze
  STRENGTH_LABELS = { "obligatoria" => "Obligatoria", "preferencia" => "Preferencia" }.freeze
  STRENGTH_HINTS = {
    "obligatoria" => "Gana a mantener las compañías juntas. Solo cede para que nadie quede solo en un cuarto.",
    "preferencia" => "Se cumple si no separa compañías ni deja a nadie solo."
  }.freeze
  STRENGTH_TONES = { "obligatoria" => :rose, "preferencia" => :blue }.freeze
  YES_NO = { "si" => "Sí", "no" => "No" }.freeze
  GENDER_OPTIONS = { "M" => "Mujer", "H" => "Hombre" }.freeze
  HALLWAY_GENDER_OPTIONS = { "M" => "Mujeres", "H" => "Hombres", "auto" => "Automático" }.freeze

  JOVENES_LINE = { "field" => "rol", "op" => "es_uno_de", "values" => [ "joven" ] }.freeze

  enum :kind, { lugar: 0, grupo: 1, roles: 2 }
  enum :strength, { obligatoria: 0, preferencia: 1 }

  before_validation :tidy
  before_validation :assign_number, on: :create
  validate :lines_are_complete
  validate :settings_are_complete

  scope :ordered, -> { order(:number) }
  scope :enabled, -> { where(active: true) }

  def self.choices(key)
    case key
    when "rol" then Participant::ROLE_LABELS
    when "genero" then GENDER_OPTIONS
    when "estaca" then Participant.stakes.keys.to_h { |stake| [ stake, Participant.stake_short_name(stake) ] }
    when "barrio" then Participant.wards.keys.to_h { |ward| [ ward, Participant.ward_label(ward) ] }.sort_by { |_, label| I18n.transliterate(label) }.to_h
    when "llego" then YES_NO
    when "condicion" then Participant::CRITICAL_MEDICAL.keys.index_by(&:itself)
    when "pasillo" then Hallway.ordered.pluck(:id, :name).to_h
    when "genero_pasillo" then HALLWAY_GENDER_OPTIONS
    when "cerca_de" then near_place_choices
    else {}
    end
  end

  def self.near_place_choices
    map = HotelMap.current
    map.places.to_h { |place| [ place.code, place.name ] }
       .merge(map.emergency.to_h { |zone| [ "emergencia-#{zone["code"]}", "Zona de emergencia #{zone["code"]}" ] })
  end

  def self.field_for(section, key)
    (section.to_s == "place" ? PLACE_FIELDS : PERSON_FIELDS)[key.to_s]
  end

  def self.op_label(field, op)
    field.op_labels[op] || OPS.fetch(field.type)[op]
  end

  def strength_label = STRENGTH_LABELS.fetch(strength)
  def kind_label = KIND_LABELS.fetch(kind)
  def scope = settings["scope"].presence || "cuarto"
  def limit = settings["max"].to_i
  def group_field = settings["field"]
  def other_roles = Array(settings["roles"])

  def who_lines = lines(who)
  def place_lines = lines(place)

  def sentence
    must = preferencia? ? "deberían" : "deben"
    case kind
    when "lugar"
      "#{subject.upcase_first} #{"no " if negated?}#{must} quedar #{phrases("place", place_lines).to_sentence}"
    when "grupo"
      verb = preferencia? ? "no debería" : "no debe"
      if group_field == "edad"
        "Entre #{subject} que compartan cuarto #{verb} haber más de #{limit} años de diferencia"
      else
        "En un cuarto #{verb} haber más de #{limit} #{subject} #{GROUP_FIELDS.fetch(group_field, "")}".strip
      end
    when "roles"
      roles = other_roles.map { |rol| Participant.role_label(rol) }.to_sentence(last_word_connector: " ni ", two_words_connector: " ni ")
      "#{subject.upcase_first} no #{must} compartir #{SCOPES.fetch(scope, scope)} con #{roles}"
    end
  end

  def subject
    lines = who_lines.reject { |line| people_word == "jóvenes" && line == JOVENES_LINE }
    [ people_word, phrases("who", lines).to_sentence.presence ].compact.join(" ")
  end

  def phrases(section, lines)
    lines.map { |line| phrase(section, line) }
  end

  def phrase(section, line)
    field = self.class.field_for(section, line["field"])
    yes = line["op"] != "no_es"
    case field.type
    when :number
      amount = number_phrase(line)
      case field.key
      when "edad" then "de #{with_unit(line, "años")}"
      when "compania" then line["op"] == "igual" ? "de la compañía #{line["value"]}" : "de la compañía número #{amount}"
      when "capacidad" then "en cuartos de #{with_unit(line, "camas")}"
      when "posicion" then line["op"] == "hasta" ? "entre los primeros #{line["value"]} cuartos del pasillo" : "en el cuarto #{amount} desde el inicio del pasillo"
      when "posicion_final" then line["op"] == "hasta" ? "entre los últimos #{line["value"]} cuartos del pasillo" : "en el cuarto #{amount} desde el final del pasillo"
      when "distancia_staff" then "a #{with_unit(line, "cuartos")} del staff"
      end
    when :list then yes ? "en el cuarto #{line["value"]}" : "fuera del cuarto #{line["value"]}"
    else
      values = choice_labels(field.key, line["values"])
      case field.key
      when "rol" then yes ? "con rol #{values}" : "que no sean #{values}"
      when "genero" then yes ? "de género #{values.downcase}" : "que no sean de género #{values.downcase}"
      when "estaca" then yes ? "de la estaca #{values}" : "que no son de la estaca #{values}"
      when "barrio" then yes ? "del barrio #{values}" : "que no son del barrio #{values}"
      when "condicion" then yes ? "con #{values.downcase}" : "sin #{values.downcase}"
      when "llego" then (line["values"] == [ "si" ]) == yes ? "que ya llegaron" : "que todavía no llegan"
      when "pasillo" then yes ? "en el pasillo #{values}" : "fuera del pasillo #{values}"
      when "genero_pasillo" then yes ? "en pasillos de #{values.downcase}" : "fuera de los pasillos de #{values.downcase}"
      when "cerca_de" then yes ? "cerca de #{values}" : "lejos de #{values}"
      end
    end
  end

  private
    def number_phrase(line)
      value, other = line["value"], line["value2"]
      { "igual" => value, "distinto" => "distinto de #{value}", "mayor" => "más de #{value}", "menor" => "menos de #{value}",
        "desde" => "#{value} o más", "hasta" => "#{value} o menos", "entre" => "entre #{value} y #{other}" }.fetch(line["op"])
    end

    def with_unit(line, unit)
      value = line["value"]
      case line["op"]
      when "desde" then "#{value} #{unit} o más"
      when "hasta" then "#{value} #{unit} o menos"
      when "distinto" then "un número de #{unit} distinto de #{value}"
      else "#{number_phrase(line)} #{unit}"
      end
    end

    def choice_labels(key, values)
      options = self.class.choices(key)
      Array(values).map { |value| options[value] || options[value.to_s] || value }
                   .to_sentence(last_word_connector: " o ", two_words_connector: " o ")
    end

    def people_word
      roles = who_lines.select { |line| line["field"] == "rol" && line["op"] == "es_uno_de" }.flat_map { |line| Array(line["values"]) }
      roles.any? && roles.all?("joven") ? "jóvenes" : "personas"
    end

    def lines(list)
      Array(list).map { |line| line.respond_to?(:to_unsafe_h) ? line.to_unsafe_h : line.to_h }.map(&:stringify_keys)
    end

    def tidy
      self.who = clean_lines(who, PERSON_FIELDS)
      self.place = lugar? ? clean_lines(place, PLACE_FIELDS) : []
      self.negated = false unless lugar?
      self.settings = (settings || {}).to_h.stringify_keys.slice("field", "max", "roles", "scope").compact_blank
      settings["roles"] = Array(settings["roles"]).compact_blank if settings.key?("roles")
    end

    def clean_lines(list, fields)
      list = list.values if list.is_a?(Hash) || list.respond_to?(:to_unsafe_h) && !list.is_a?(Array)
      lines(list).filter_map do |line|
        field = fields[line["field"].to_s]
        next unless field

        op = OPS.fetch(field.type).key?(line["op"].to_s) ? line["op"].to_s : OPS.fetch(field.type).keys.first
        cleaned = { "field" => field.key, "op" => op }
        case field.type
        when :number
          cleaned["value"] = line["value"].to_s.strip
          cleaned["value2"] = line["value2"].to_s.strip if op == "entre"
        when :list then cleaned["value"] = line["value"].to_s.strip
        else cleaned["values"] = Array(line["values"]).map(&:to_s).compact_blank.uniq
        end
        cleaned
      end.first(MAX_LINES)
    end

    def lines_are_complete
      [ [ "Quiénes", who_lines, PERSON_FIELDS ], [ "Dónde", place_lines, PLACE_FIELDS ] ].each do |name, list, fields|
        list.each do |line|
          field = fields.fetch(line["field"])
          problem = case field.type
          when :number
            numbers = [ line["value"], (line["value2"] if line["op"] == "entre") ].compact
            if numbers.any? { |value| value !~ /\A\d{1,3}\z/ } then "lleva un número"
            elsif line["op"] == "entre" && line["value"].to_i > line["value2"].to_i then "tiene un rango imposible (#{line["value"]} a #{line["value2"]})"
            end
          when :list then "lleva al menos un cuarto" if line["value"].blank?
          else "lleva al menos una opción" if line["values"].empty?
          end
          errors.add(:base, "En «#{name}», «#{field.label}» #{problem}") if problem
        end
      end
      errors.add(:base, "Falta decir dónde: agrega al menos un filtro en «Dónde»") if lugar? && place_lines.empty?
    end

    def settings_are_complete
      if grupo?
        errors.add(:base, "Elige qué se limita dentro del cuarto") unless GROUP_FIELDS.key?(group_field)
        minimum = group_field == "edad" ? 0 : 1
        errors.add(:base, "El límite va de #{minimum} a 12") unless settings["max"].to_s.match?(/\A\d{1,2}\z/) && limit.between?(minimum, 12)
      elsif roles?
        errors.add(:base, "Elige con qué roles no deben compartir") if other_roles.empty?
        errors.add(:base, "Elige si es el cuarto o el pasillo") unless SCOPES.key?(scope)
      end
    end

    def assign_number
      return if number

      setting = AppSetting.find_or_create_by!(key: LAST_NUMBER_KEY) { |row| row.value = "0" }
      setting.with_lock do
        self.number = [ setting.value.to_i, self.class.maximum(:number).to_i ].max + 1
        setting.update!(value: number.to_s)
      end
    end
end
