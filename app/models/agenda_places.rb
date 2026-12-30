module AgendaPlaces
  SETTING = "agenda_lugares".freeze

  def self.key(location)
    location.to_s.parameterize
  end

  def self.codes
    JSON.parse(AppSetting[SETTING].presence || "{}")
  end

  def self.for(location)
    HotelMap.current.place(codes[key(location)])
  end

  def self.locations
    Activity.where.not(location: [ nil, "" ]).order(:starts_at).pluck(:location).group_by { |location| key(location) }
            .map { |key, names| { key: key, name: names.first, activities: names.size } }.sort_by { |place| -place[:activities] }
  end

  def self.update(chosen)
    before = codes
    locations = self.locations.select { |place| chosen.key?(place[:key]) }
    after = before.merge(locations.to_h { |place| [ place[:key], HotelMap.current.place(chosen[place[:key]])&.code ] }).compact
    return [] if after == before

    AppSetting[SETTING] = after.to_json
    locations.reject { |place| after[place[:key]] == before[place[:key]] }.pluck(:name)
  end
end
