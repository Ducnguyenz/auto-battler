class_name Bench
extends Node2D
## Khu bench: quân xếp THEO Ô (dùng UnitGrid), arena thì thả tự do.
## Quy ước:
##   - unit thả NGOÀI vùng bench  -> không can thiệp (tự do)
##   - unit thả TRONG vùng bench  -> snap về ô trống gần nhất
##     (hết ô -> trả về vị trí cũ)
## Làm việc với Unit (unit.gd gọi qua group "bench").

@export var tile_size := Vector2i(32, 32)

## Chỉ số hằng dùng để trả về "không có ô"
const NO_TILE := Vector2i(-9999, -9999)

@onready var _grid: UnitGrid = $UnitGrid

func _ready() -> void:
	add_to_group("bench")

## Vùng bench theo toạ độ thế giới
func get_area_rect() -> Rect2:
	var sz := Vector2(_grid.size) * Vector2(tile_size)
	return Rect2(global_position, sz)

## Pixel -> ô lưới (theo toạ độ toàn cục)
func get_tile_from_global(pos: Vector2) -> Vector2i:
	return Vector2i(
		floori((pos.x - global_position.x) / tile_size.x),
		floori((pos.y - global_position.y) / tile_size.y))

## Ô -> tâm ô theo toạ độ toàn cục
func get_global_from_tile(tile: Vector2i) -> Vector2:
	return global_position + Vector2(tile) * Vector2(tile_size) + Vector2(tile_size) * 0.5

func _in_grid(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.x < _grid.size.x and tile.y >= 0 and tile.y < _grid.size.y

## Yêu cầu đặt unit tại drop_pos. Trả về vị trí phải đứng.
## fallback = vị trí trở về khi không đặt được (vd bench full).
func place_request(unit: Node, drop_pos: Vector2, fallback: Vector2) -> Vector2:
	# 1) thả ngoài bench: bỏ đăng ký với lưới (nếu có) và giữ nguyên chỗ thả
	if not get_area_rect().has_point(drop_pos):
		_grid.remove_unit(unit)
		return drop_pos

	# 2) thả trong bench: chọn ô trống gần nhất
	if _grid.is_grid_full():
		_grid.remove_unit(unit)
		return fallback

	var tile := get_tile_from_global(drop_pos)
	if not _in_grid(tile) or _grid.is_tile_occupied(tile):
		tile = _nearest_empty_tile(drop_pos)
		if tile == NO_TILE:
			return fallback

	_grid.add_unit(tile, unit)   # add_unit tự gán lại ô (unit có thể đổi ô)
	return get_global_from_tile(tile)

## Ô trống gần nhất với 1 điểm (không tính ô hiện tại của unit)
func _nearest_empty_tile(near_pos: Vector2) -> Vector2i:
	var best := NO_TILE
	var best_d := INF
	for t: Vector2i in _grid.units:
		if _grid.is_tile_occupied(t):
			continue
		var d := get_global_from_tile(t).distance_squared_to(near_pos)
		if d < best_d:
			best_d = d
			best = t
	return best

## Cho unit đã đăng ký ra khỏi lưới (gọi khi bắt đầu kéo)
func free_slot_for(unit: Node) -> void:
	_grid.remove_unit(unit)

## Bao nhiêu quân trên bench
func unit_count() -> int:
	return _grid.get_all_units().size()

func is_full() -> bool:
	return _grid.is_grid_full()