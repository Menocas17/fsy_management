module AgendaPlaces
  SETTING = "agenda_lugares".freeze
  Spot = Data.define(:name, :x, :y, :code)

  def self.key(location)
    location.to_s.parameterize
  end

  def self.for(location)
    saved = stored[key(location)] or return named_salon(location)

    reference = HotelMap.current.place(saved["code"])
    Spot.new(name: reference&.name || location.squish, x: saved["x"], y: saved["y"], code: reference&.code)
  end

  def self.locations
    Activity.where.not(location: [ nil, "" ]).order(:starts_at).pluck(:location).group_by { |location| key(location) }
            .map { |key, names| { key: key, name: names.first.squish, activities: names.size } }.sort_by { |place| -place[:activities] }
  end

  def self.find(key)
    halls = Company::DINING_HALL_LABELS.values.map { |name| { key: key(name), name: name } }
    (locations + halls).find { |place| place[:key] == key }
  end

  def self.placed?(key)
    stored.key?(key)
  end

  def self.named_salon(location)
    salon = HotelMap.current.places.find { |place| place.kind == "salon" && key(place.name) == key(location) }
    Spot.new(name: salon.name, x: salon.x, y: salon.y, code: salon.code) if salon
  end

  def self.locate(key, x:, y:, code: nil)
    map = HotelMap.current
    reference = map.place(code)
    x, y = reference ? [ reference.x, reference.y ] : [ Float(x, exception: false), Float(y, exception: false) ]
    return false unless x && y && map.cover?(x, y)

    save(stored.merge(key => { "x" => x.round(1), "y" => y.round(1), "code" => reference&.code }.compact))
    true
  end

  def self.remove(key)
    save(stored.except(key)) if stored.key?(key)
  end

  def self.stored
    JSON.parse(AppSetting[SETTING].presence || "{}")
  end

  def self.save(places)
    AppSetting[SETTING] = places.to_json
  end
  private_class_method :stored, :save, :named_salon
end
