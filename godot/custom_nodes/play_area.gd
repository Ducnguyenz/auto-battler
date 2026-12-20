class_name PlayArea
extends Node2D
## Vùng lưới đặt unit trên arena (không dùng TileMapLayer).
## Arena đã được bake thành ảnh (arena_baked.png -> Sprite2D) nên runtime không còn TileMapLayer để gọi local_to_map()/map_to_local(); thay vào đó dùng toàn học tile thủ công.
## Cấu trúc chuẩn: Arena > ArenaUnitGrid (unit_grid.gd, theo dõi ô trống/đầy) + ArenaPlayArea (play_area.gd, vị trí = gốc lưới ô (0,0), grid = ArenaUnitGrid, tile_size = kích thước một ô pixel).
## PlayArea chỉ lo toàn học vị trí + snap; "ô nào trống" thì hỏi UnitGrid.

## Kích thước một ô theo pixel. Ảnh arena mỗi ô 32x32.
@export var tile_size := Vector2i(32, 32)

## Lưới theo dõi ô trống. Null vẫn tính toán được (snap thuần).
@export var grid: UnitGrid

## Viền sáng của vùng này. UnitMover bật khi bắt đầu kéo và tắt khi thả/huỷ
## — xem `custom_nodes/unit_mover.gd`. Để trống cũng được (không có viền).
@export var tile_highlighter: TileHighlighter

## Viền bao quanh cả khu (để biết vùng nào thả được). Cũng do UnitMover bật/tắt.
@export var area_border: AreaBorder

## Khi hai vùng chồng nhau, vùng có `priority` cao hơn được ưu tiên nhận thả.
@export var priority := 0

## Dấu hiệu "không có ô" khi trả về kết quả.
const NO_TILE := Vector2i(-9999, -9999)


## Đăng ký vùng vào group "play_area".
func _ready() -> void:
	add_to_group("play_area")


## Gốc lưới (ô 0,0 góc trên-trái). Lấy từ grid nếu có, không thì lấy vị trí của mình.
func _origin() -> Vector2:
	return grid.global_position if grid else global_position


## Toạ độ thế giới -> chỉ số ô (floor vị trí từ gốc lưới).
func get_tile_from_global(pos: Vector2) -> Vector2i:
	var origin := _origin()
	return Vector2i(
		floori((pos.x - origin.x) / float(tile_size.x)),
		floori((pos.y - origin.y) / float(tile_size.y)))


## Chỉ số ô -> tâm ô theo toạ độ thế giới.
func get_global_from_tile(tile: Vector2i) -> Vector2:
	return _origin() + Vector2(tile) * Vector2(tile_size) + Vector2(tile_size) * 0.5


## Điểm dùng để chọn ô — một nguồn sự thật cho cả vẽ viền lẫn thả:
## đang kéo một unit (group "dragging") -> lấy tâm unit đó để ô sáng trùng với chỗ unit sẽ hạ xuống (không lệch vì offset chỗ nắm chuột); không kéo -> theo chuột.
func get_pointer_global() -> Vector2:
	if is_inside_tree():
		var dragged := get_tree().get_first_node_in_group("dragging")
		if dragged is Node2D:
			return (dragged as Node2D).global_position
	return get_global_mouse_position()


## Ô đang được trỏ (theo get_pointer_global).
func get_hovered_tile() -> Vector2i:
	return get_tile_from_global(get_pointer_global())


## Ô có nằm trong lưới không.
func is_tile_in_bounds(tile: Vector2i) -> bool:
	if grid:
		return tile.x >= 0 and tile.x < grid.size.x \
			and tile.y >= 0 and tile.y < grid.size.y
	return tile.x >= 0 and tile.y >= 0


## Vùng chữ nhật của lưới theo toạ độ thế giới (để biết điểm thả có thuộc vùng không).
func get_area_rect() -> Rect2:
	var cells := Vector2(grid.size) if grid else Vector2.ONE
	return Rect2(_origin(), cells * Vector2(tile_size))


## Ô này đã có unit chưa.
func is_tile_occupied(tile: Vector2i) -> bool:
	return grid != null and grid.is_tile_occupied(tile)


## Unit (record) đang ở một ô của vùng này (null nếu trống). Dùng để đổi chỗ.
func get_unit_at(tile: Vector2i) -> UnitRec:
	if grid:
		return grid.get_unit_at(tile)
	return null


## Đăng ký bắt đầu kéo / thu hồi: bỏ record khỏi lưới để tìm ô mới.
func free_slot_for(rec: UnitRec) -> void:
	_detach(rec)


## Tạm gỡ toàn bộ record khỏi lưới (vẫn giữ record + vị trí) để cắt hoàn toàn khỏi field/combiner trong lúc đánh. Dùng cho arena khi vào trận.
func detach_units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if grid == null:
		return out
	for rec: UnitRec in grid.get_all_units():
		if rec == null:
			continue
		out.append({"rec": rec, "tile": rec.tile, "pos": rec.pos})
		grid.remove_unit(rec)
	return out


## Gán lại các record đã tạm gỡ. Ưu tiên đúng ô cũ; nếu ô đã bị chiếm thì lấy ô trống đầu tiên.
func restore_units(snapshot: Array[Dictionary]) -> void:
	if grid == null:
		return
	for entry: Dictionary in snapshot:
		var rec := entry.get("rec") as UnitRec
		if rec == null:
			continue
		var tile: Vector2i = entry.get("tile", Vector2i(-1, -1))
		if tile.x < 0 or tile.y < 0 or grid.is_tile_occupied(tile):
			tile = grid.get_first_empty_tile()
			if tile.x < 0:
				continue
		grid.add_unit(tile, rec)
		rec.area = self
		rec.pos = entry.get("pos", rec.pos)


## Xử lý đặt một record. Trả về vị trí record phải đứng:
## thả trong lưới -> snap vào ô (ưu tiên ô trống gần nhất); thả ngoài lưới -> giữ nguyên vị trí thả (tự do); lưới đầy -> trở về `fallback` (vị trí cũ khi kéo).
func place_request(rec: UnitRec, drop_pos: Vector2, fallback: Vector2) -> Vector2:
	if rec == null:
		return drop_pos

	# 1) thả ngoài lưới: bỏ đăng ký (nếu có), đứng tự do
	if not is_tile_in_bounds(get_tile_from_global(drop_pos)):
		_detach(rec)
		return drop_pos

	if grid == null:
		return drop_pos

	# 2) thả trong lưới: chọn ô trống gần nhất
	var tile := get_tile_from_global(drop_pos)
	if grid.is_tile_occupied(tile):
		tile = _nearest_empty_tile(drop_pos)
		if tile == NO_TILE:
			_detach(rec)
			return fallback

	grid.remove_unit(rec)      # don o cu truoc (an toan ca khi goi lai lien tuc)
	grid.add_unit(tile, rec)
	rec.area = self
	return get_global_from_tile(tile)


## Bỏ record khỏi lưới của vùng này (không dùng toạ độ).
func _detach(rec: UnitRec) -> void:
	if rec == null:
		return
	if grid:
		grid.remove_unit(rec)
	if rec.area == self:
		rec.area = null
	rec.tile = Vector2i(-1, -1)


## Ô trống gần nhất với một điểm (không tính ô hiện tại của unit).
func _nearest_empty_tile(near_pos: Vector2) -> Vector2i:
	var best := NO_TILE
	var best_d := INF
	for t: Vector2i in grid.units:
		if grid.is_tile_occupied(t):
			continue
		var d := get_global_from_tile(t).distance_squared_to(near_pos)
		if d < best_d:
			best_d = d
			best = t
	return best
