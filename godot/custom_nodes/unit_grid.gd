class_name UnitGrid
extends Node2D
## Lưới ô đơn giản: giữ "ô nào có unit, ô nào trống".
## Giá trị trong `units` là UnitRec (dữ liệu), không phải node: unit trên bàn được vẽ bằng MultiMesh (xem unit_rec.gd).
## Node thật (unit.tscn) để dành cho giai đoạn trận đấu. Khi record có node thật, lưới nghe `tree_exited` để tự nhả ô nếu node bị xoá trực tiếp.

signal unit_grid_changed

## Số ô theo hai chiều (ví dụ Vector2i(10, 2) = bench 10 ô × 2 hàng).
@export var size: Vector2i

## Vector2i (ô) -> UnitRec, hoặc null nếu ô trống.
var units: Dictionary

## Các ô đang được giữ chỗ cho unit đang kéo để tránh việc mua từ shop hoặc sinh unit mới chiếm mất chỗ cũ.
var _reserved_tiles: Array[Vector2i] = []

## UnitRec -> [node thật, Callable] cho các record đang có `rec.unit`.

## Chỉ tồn tại khi giai đoạn trận đấu gán node thật vào record; bình thường rỗng.
var _tree_watches := {}


## Khởi tạo mọi ô về trống và nối theo dõi thay đổi lưới.
func _ready() -> void:
	units.clear()
	for i in size.x:
		for j in size.y:
			units[Vector2i(i, j)] = null


## Đặt một record vào ô chỉ định (không kiểm tra trống/ô hợp lệ).
func add_unit(tile: Vector2i, rec: UnitRec) -> void:
	if rec != null and rec.tile.x >= 0 and rec.tile != tile \
		and units.get(rec.tile, null) == rec:
		# Gọi lại mã cũ remove_unit: dọn ô cũ để không còn hai ô cùng giữ một record.
		units[rec.tile] = null
	units[tile] = rec
	_reserved_tiles.erase(tile)
	if rec != null:
		rec.tile = tile
		sync_unit_watch(rec)
	unit_grid_changed.emit()


## Bỏ một record khỏi lưới (khi unit đã được kéo ra / bị thu hồi).
func remove_unit(rec: UnitRec) -> void:
	if rec == null:
		return
	_unwatch_unit(rec)
	# Đường tắt: record nhớ ô của nó -> khỏi phải quét cả lưới.
	if rec.tile.x >= 0 and units.get(rec.tile, null) == rec:
		units[rec.tile] = null
		rec.tile = Vector2i(-1, -1)
		unit_grid_changed.emit()
		return
	for tile: Vector2i in units:
		if units[tile] == rec:
			units[tile] = null
			rec.tile = Vector2i(-1, -1)
			unit_grid_changed.emit()
			break


## Gọi lại khi `rec.unit` vừa được gán/gỡ (UnitRec tự gọi), hoặc sau khi đặt record vào lưới. Không quét toàn lưới mỗi frame: chỉ nối một signal theo ô.
func sync_unit_watch(rec: UnitRec) -> void:
	_unwatch_unit(rec)
	if rec == null or rec.unit == null or not is_instance_valid(rec.unit):
		return
	var tile := _tile_of(rec)
	if tile.x < 0:
		return
	var cb := _on_unit_tree_exited.bind(rec, tile)
	_tree_watches[rec] = [rec.unit, cb]
	if not rec.unit.tree_exited.is_connected(cb):
		rec.unit.tree_exited.connect(cb)


## Ô hiện tại của record (đường tắt `rec.tile`, fallback quét khi cần).
func _tile_of(rec: UnitRec) -> Vector2i:
	if rec == null:
		return Vector2i(-1, -1)
	if rec.tile.x >= 0 and units.get(rec.tile, null) == rec:
		return rec.tile
	for tile: Vector2i in units:
		if units[tile] == rec:
			return tile
	return Vector2i(-1, -1)


## Ngắt theo dõi tree_exited của một record.
func _unwatch_unit(rec: UnitRec) -> void:
	if rec == null or not _tree_watches.has(rec):
		return
	var watch: Array = _tree_watches[rec]
	var node: Node = watch[0]
	var cb: Callable = watch[1]
	if is_instance_valid(node) and node.tree_exited.is_connected(cb):
		node.tree_exited.disconnect(cb)
	_tree_watches.erase(rec)


## Node thật bị xoá trực tiếp (không qua UnitSpawner.despawn) -> nhả ô ngay. Chỉ nhả khi node thực sự bị xoá, không nhả khi chỉ reparent.
func _on_unit_tree_exited(rec: UnitRec, tile: Vector2i) -> void:
	if rec == null or units.get(tile, null) != rec:
		_unwatch_unit(rec)
		return
	var node := rec.unit
	if node != null and is_instance_valid(node) and not node.is_queued_for_deletion():
		return
	_unwatch_unit(rec)
	units[tile] = null
	if rec.tile == tile:
		rec.tile = Vector2i(-1, -1)
	if rec.area != null and is_instance_valid(rec.area) \
		and is_instance_valid(rec.area.grid) and rec.area.grid == self:
		rec.area = null
	rec.unit = null
	unit_grid_changed.emit()

## Ô này đã có unit chưa (hoặc đang bị giữ chỗ do đang kéo)?
func is_tile_occupied(tile: Vector2i) -> bool:
	return units.get(tile, null) != null or _reserved_tiles.has(tile)


## Giữ chỗ một ô cho unit đang kéo.
func reserve_tile(tile: Vector2i) -> void:
	if not _reserved_tiles.has(tile):
		_reserved_tiles.append(tile)


## Nhả chỗ đã giữ của một ô.
func unreserve_tile(tile: Vector2i) -> void:
	_reserved_tiles.erase(tile)


## Ô đang được giữ chỗ cho unit đang kéo không.
func is_tile_reserved(tile: Vector2i) -> bool:
	return _reserved_tiles.has(tile)


## Nhả toàn bộ chỗ đã giữ.
func clear_reservations() -> void:
	_reserved_tiles.clear()


## Unit đang nằm ở ô này (null nếu trống).
func get_unit_at(tile: Vector2i) -> UnitRec:
	return units.get(tile, null) as UnitRec

## Lưới đã đầy chưa?
func is_grid_full() -> bool:
	return units.keys().all(is_tile_occupied)

## Ô trống đầu tiên.
func get_first_empty_tile() -> Vector2i:
	for tile: Vector2i in units:
		if not is_tile_occupied(tile):
			return tile
	return Vector2i(-1, -1)

## Toàn bộ unit đang nằm trong lưới.
func get_all_units() -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	for u in units.values():
		if u != null:
			out.append(u as UnitRec)
	return out
