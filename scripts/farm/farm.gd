class_name Farm
extends RefCounted

enum Tile { SOIL, SNOW, SAPLING, PINE, DECORATED, DEPOT, ROCK }

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)
]
const LEGEND := ".*sPXD#"
const MAX_CARGO := 255

var size := Vector2i.ZERO
var tiles := PackedByteArray()
var drone := Vector2i.ZERO
var drone_from := Vector2i.ZERO
var cargo := 0
var delivered := 0
var grow_ticks := 120
var revision := 0

var _growing := {}

func load_map(rows: Array, start: Vector2i) -> void:
	size = Vector2i(rows[0].length(), rows.size())
	tiles.resize(size.x * size.y)
	drone = start
	drone_from = start
	cargo = 0
	delivered = 0
	_growing.clear()
	for y in size.y:
		assert(rows[y].length() == size.x, "Map rows must be the same length")
		for x in size.x:
			var tile := LEGEND.find(rows[y][x])
			assert(tile >= 0, "Unknown map character")
			set_tile(Vector2i(x, y), tile)

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y 

## Everything outside the map is a rock
func get_tile(cell: Vector2i) -> int:
	if not in_bounds(cell):
		return Tile.ROCK
	return tiles[cell.y * size.x + cell.x]

func set_tile(cell: Vector2i, tile: int) -> void:
	var index := cell.y * size.x + cell.x
	tiles[index] = tile
	if tile == Tile.SAPLING:
		_growing[index] = grow_ticks
	else:
		_growing.erase(index)
	revision += 1

func grow() -> void:
	for index: int in _growing.keys():
		_growing[index] -= 1
		if _growing[index] <= 0:
			@warning_ignore("integer_division")
			set_tile(Vector2i(index % size.x, index / size.x), Tile.PINE)

## Drone command stuff, if success return true (opsec)
func move(direction: int) -> bool:
	drone_from = drone
	if direction >= DIRECTIONS.size():
		return false
	var target := drone + DIRECTIONS[direction]
	if get_tile(target) == Tile.ROCK:
		return false
	drone = target
	return true

func act(action: int) -> bool:
	drone_from = drone
	match action:
		1: return _replace(Tile.SNOW, Tile.SOIL)
		2: return _replace(Tile.SOIL, Tile.SAPLING)
		3: return _chop()
		4: return _replace(Tile.PINE, Tile.DECORATED)
		5: return _deliver()
	return false

func _replace(before: int, after: int) -> bool:
	if get_tile(drone) != before:
		return false
	set_tile(drone, after)
	return true

func _chop() -> bool:
	if cargo >= MAX_CARGO or not _replace(Tile.PINE, Tile.SOIL):
		return false
	cargo += 1
	return true

func _deliver() -> bool:
	if get_tile(drone) != Tile.DEPOT or cargo == 0:
		return false
	delivered += cargo
	cargo = 0
	return true
