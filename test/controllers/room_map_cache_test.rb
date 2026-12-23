require "test_helper"

# El mapa del hotel guarda en caché el fondo del plano y sus referencias (room_maps/show), que no cambian sin
# desplegar; los cuartos se pintan en cada visita. Con la caché encendida, quién duerme dónde se ve al momento.
class RoomMapCacheTest < ActionDispatch::IntegrationTest
  setup do
    @cache, @perform, @fragments = Rails.cache, ActionController::Base.perform_caching, ActionController::Base.cache_store
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ActionController::Base.cache_store = Rails.cache
    ActionController::Base.perform_caching = true

    sign_in_as(users(:one))
    Hallway.create!(name: "A1", position: 1, new_rooms: "017-020", new_rooms_capacity: 4)
  end

  teardown do
    Rails.cache = @cache
    ActionController::Base.cache_store = @fragments
    ActionController::Base.perform_caching = @perform
  end

  test "the plan comes from the cache and the rooms stay live" do
    get room_map_path
    assert_select "polygon[data-room='017'][data-state=empty]"
    assert_select "path.hotel-map-layer", HotelMap::LAYERS.size

    participants(:juan).update!(room: "017")
    get room_map_path
    assert_select "polygon[data-room='017'][data-state=#{participants(:juan).gender}]"
    assert_select "path.hotel-map-layer", HotelMap::LAYERS.size
    assert_select ".hotel-map-hallway", HotelMap.current.hallways.size
  end
end
