# El plano del hotel para el mapa de cuartos (RoomMapsController): trazado del PDF «Mapa Hotel LasMercedes» y
# guardado en config/hotel_las_mercedes_map.json. Solo es dibujo: dónde está cada cuarto (por su número), los
# edificios, jardines y piscinas por capa, los pasillos, las referencias del hotel y las zonas de emergencia.
# Quién duerme dónde, las camas y los pasillos de verdad siguen en Room/Hallway y participants.room; un cuarto
# del plano que no está en el hotel configurado se dibuja como «no se usa», y uno configurado que no está en el
# plano (el 165, o uno creado a mano) se lista aparte.
class HotelMap
  FILE = Rails.root.join("config/hotel_las_mercedes_map.json")

  # El orden en que se pintan las capas: lo de abajo primero.
  LAYERS = %w[garden deck gray green water navy brown amber].freeze
  # Cuánto escalón se borra al suavizar cada capa (unidades del plano): los andenes, trazados más toscos, más.
  SMOOTHING = Hash.new(1.4).merge("gray" => 2.4, "deck" => 2.4).freeze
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

  attr_reader :name, :view_box, :rooms_box, :layers, :hallways, :rooms, :blocks, :places, :emergency, :labels, :version

  def initialize(data)
    @name = data.fetch("name")
    @view_box = data.fetch("view_box")
    @rooms_box = data.fetch("rooms_box")
    @layers = data.fetch("layers").slice(*LAYERS)
    @hallways = data.fetch("hallways")
    @rooms = data.fetch("rooms").map { |room| Shape.new(number: room["number"], points: room["points"], x: room["x"], y: room["y"]) }
    @blocks = data.fetch("blocks").map { |block| Block.new(**block.symbolize_keys.slice(:code, :label, :points, :x, :y)) }
    @places = data.fetch("places").map { |place| Place.new(**place.symbolize_keys.slice(:code, :name, :kind, :x, :y)) }
    @emergency = data.fetch("emergency")
    @labels = data.fetch("labels")
    @rooms_by_number = @rooms.index_by(&:number)
    @version = Digest::MD5.hexdigest(data.to_json)[0, 12]
  end

  # Las capas listas para dibujar, sin los escalones del trazo (SmoothPath). Se calcula una vez por proceso, y la
  # vista además guarda el fondo en caché.
  def smooth_layers
    @smooth_layers ||= layers.to_h { |layer, path| [ layer, SmoothPath.call(path, tolerance: SMOOTHING[layer]) ] }
  end

  def room(number)
    @rooms_by_number[number.to_s]
  end

  def include?(number)
    @rooms_by_number.key?(number.to_s)
  end

  def block(code)
    blocks.find { |block| block.code == code.to_s }
  end
end
