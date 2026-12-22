class ChangelogEntry
  FILE = Rails.root.join("config/changelog.yml")
  ANNOUNCED_KEY = "changelog_announced_id"

  attr_reader :id, :date, :title, :summary, :changes, :roles

  def initialize(id:, date:, title:, summary:, changes: [], roles: [])
    @id = id.to_s
    @date = date.is_a?(Date) ? date : Date.parse(date.to_s)
    @title = title
    @summary = summary
    @changes = Array(changes).map { |change| Change.from(change) }
    @roles = Array(roles).map(&:to_s)
  end

  Change = Data.define(:text, :roles) do
    def self.from(value)
      return new(text: value.to_s, roles: []) unless value.is_a?(Hash)

      attrs = value.transform_keys(&:to_s)
      return new(text: attrs.map { |key, val| "#{key}: #{val}" }.join, roles: []) unless attrs.key?("text")

      new(text: attrs["text"].to_s, roles: Array(attrs["roles"]).map(&:to_s))
    end

    def for?(participant)
      participant.nil? || roles.empty? || roles.include?(participant.rol.to_s)
    end

    def to_s = text
  end

  def changes_for(participant)
    changes.select { |change| change.for?(participant) }
  end

  def self.all(file = FILE)
    @loaded ||= {}
    key = [ file.to_s, File.mtime(file) ]
    @loaded = { key => parse(file) } unless @loaded.key?(key)
    @loaded[key]
  end

  def self.parse(file)
    YAML.safe_load_file(file, permitted_classes: [ Date ]).to_a.map { |attrs| new(**attrs.symbolize_keys) }.freeze
  end

  def self.visible_to(participant, entries = all)
    entries.select { |entry| entry.for?(participant) }
  end

  def self.announce_pending!(entries = all)
    return [] if entries.empty?

    last_id = AppSetting[ANNOUNCED_KEY]
    pending = entries.any? { |entry| entry.id == last_id } ? entries.take_while { |entry| entry.id != last_id } : entries.first(1)
    pending.reverse_each(&:announce!)
    AppSetting[ANNOUNCED_KEY] = entries.first.id
    pending
  end

  def for?(participant)
    participant.nil? || roles.empty? || roles.include?(participant.rol.to_s)
  end

  def announce!
    Alert.create!(
      title: "Novedades: #{title}".truncate(120),
      body: summary,
      audience: roles.empty? ? :todos : :por_roles,
      target_roles: roles,
      priority: :informativa,
      source: :novedades,
      link_path: "/novedades##{anchor}",
      sender_name: "Novedades de la app"
    )
  end

  def anchor
    "novedad-#{id}"
  end
end
