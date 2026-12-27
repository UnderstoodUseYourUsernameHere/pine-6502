class_name FarmView
extends Node2D

@onready var tiles: TileMapLayer = $Tiles
@onready var drone: Sprite2D = $Drone

const TILE_SIZE := 16
const DRONE_FRAME := 7
const ART_PATH := "res://assets/tiles.png"
const PLACEHOLDER_COLORS := [
	"6b4a35", "e8f0f7", "8fd16f", "1f7a3d", "ffcc4d", "a8433f", "6d7580", "4db8ff" ## Soil, snow, sapling, pine, decorated, depot, rock, drone, respectively
]

var _drawn_farm: Farm
var _drawn_revision := -1

func _ready() -> void:
	var texture := _load_texture()
	var frame_size := Vector2i(TILE_SIZE, TILE_SIZE)
	
	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = frame_size
	for frame in DRONE_FRAME:
		source.create_tile(Vector2i(frame, 0))
	var tile_set := TileSet.new()
	tile_set.tile_size = frame_size
	tile_set.add_source(source, 0)
	tiles.tile_set = tile_set
	
	drone.texture = texture
	drone.region_enabled = true
	drone.region_rect = Rect2(DRONE_FRAME * TILE_SIZE, 0, TILE_SIZE, TILE_SIZE)

## How far from the next tick from 0 to 1
func show_state(computer: DroneComputer, tick_fraction: float) -> void:
	var farm := computer.farm
	if farm != _drawn_farm or farm.revision != _drawn_revision:
		_draw_tiles(farm)
	
	var progress := 1.0
	if computer.busy_total > 0:
		var remaining := computer.busy_ticks - tick_fraction
		progress = clampf(1.0 - remaining / computer.busy_total, 0.0, 1.0)
	drone.position = Vector2(farm.drone_from).lerp(Vector2(farm.drone), progress) * TILE_SIZE

func _draw_tiles(farm: Farm) -> void:
	tiles.clear()
	for y in farm.size.y:
		for x in farm.size.x:
			var cell := Vector2i(x, y)
			tiles.set_cell(cell, 0, Vector2i(farm.get_tile(cell), 0))
	_drawn_farm = farm
	_drawn_revision= farm.revision

func _load_texture() -> Texture2D:
	if ResourceLoader.exists(ART_PATH):
		return load(ART_PATH)
	var image := Image.create_empty(TILE_SIZE * 8, TILE_SIZE, false, Image.FORMAT_RGBA8)
	for frame in PLACEHOLDER_COLORS.size():
		var rect := Rect2i(frame * TILE_SIZE, 0, TILE_SIZE, TILE_SIZE)
		if frame == DRONE_FRAME:
			rect = rect.grow(-4)
		image.fill_rect(rect, Color.html(PLACEHOLDER_COLORS[frame]))
	return ImageTexture.create_from_image(image)
