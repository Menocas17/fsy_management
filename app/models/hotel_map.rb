class HotelMap
  FILE = Rails.root.join("config/hotel_las_mercedes_map.json")

  # Las capas, los andenes y las líneas los escribe script/hotel_map_layers.rb: no se editan a mano en el JSON.
  LAYERS = %w[garden deck green water navy brown amber].freeze
  PLACE_KINDS = { "amenity" => "Área del hotel", "service" => "Servicio", "salon" => "Salón" }.freeze

  Shape = Data.define(:number, :points, :x, :y)
  Block = Data.define(:code, :label, :points, :x, :y)
  Place = Data.define(:code, :name, :kind, :x, :y) do
    def kind_label = PLACE_KINDS.fetch(kind)
  end

  class << self
    # Se lee una vez por proceso: el plano no cambia sin desplegar.
    def current
      @current ||= new(JSON.parse(FILE.read))
    end
  end

  attr_reader :name, :view_box, :rooms_box, :layers, :walks, :lines, :hallways, :rooms, :blocks, :places, :emergency, :labels, :version

  def initialize(data)
    @name = data.fetch("name")
    @view_box = data.fetch("view_box")
    @rooms_box = data.fetch("rooms_box")
    @layers = data.fetch("layers").slice(*LAYERS)
    @walks = data.fetch("walks")
    @lines = data.fetch("lines")
    @hallways = data.fetch("hallways")
    @rooms = data.fetch("rooms").map { |room| Shape.new(number: room["number"], points: room["points"], x: room["x"], y: room["y"]) }
    @blocks = data.fetch("blocks").map { |block| Block.new(**block.symbolize_keys.slice(:code, :label, :points, :x, :y)) }
    @places = data.fetch("places").map { |place| Place.new(**place.symbolize_keys.slice(:code, :name, :kind, :x, :y)) }
    @emergency = data.fetch("emergency")
    @labels = data.fetch("labels")
    @rooms_by_number = @rooms.index_by(&:number)
    @version = Digest::MD5.hexdigest(data.to_json)[0, 12]
  end

  def room(number)
    @rooms_by_number[number.to_s]
  end

  def include?(number)
    @rooms_by_number.key?(number.to_s)
  end

  def cover?(x, y)
    left, top, width, height = view_box
    x.between?(left, left + width) && y.between?(top, top + height)
  end

  def place(code)
    places.find { |place| place.code == code.to_s }
  end

  def block(code)
    blocks.find { |block| block.code == code.to_s }
  end
end
