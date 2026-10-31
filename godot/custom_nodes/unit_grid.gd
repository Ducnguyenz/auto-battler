class_name UnitGrid
extends Node2D
## Luoi o don gian: giu "o nao co unit, o nao trong".
##
## Gia tri trong `units` la UnitRec (DU LIEU), khong phai node: unit tren ban duoc
## ve bang MultiMesh (components/unit_field.gd) — xem components/unit_rec.gd.
## Node that (scenes/unit/unit.tscn) de danh cho giai doan tran dau. Khi record co
## node that, luoi nghe `tree_exited` de tu nha o neu node bi xoa truc tiep (ep10).

signal unit_grid_changed

## So o theo 2 chieu (vd Vector2i(10, 2) = bench 10 o x 2 hang)
@export var size: Vector2i

## Vector2i (o) -> UnitRec, hoac null neu o trong.
var units: Dictionary

## S02E15 Bugfix 4: Cac o dang duoc giu cho cho unit dang keo
## de tranh viec mua tu shop hoac sinh unit moi chiem mat cho cu.
var _reserved_tiles: Array[Vector2i] = []

## UnitRec -> [node that, Callable] cho cac record dang co `rec.unit`.

## Chi ton tai khi giai doan tran dau gan node that vao record; binh thuong rong.
var _tree_watches := {}


func _ready() -> void:
	units.clear()
	for i in size.x:
		for j in size.y:
			units[Vector2i(i, j)] = null


## Dat 1 record vao o chi dinh (khong kiem tra trong/o hop le)
func add_unit(tile: Vector2i, rec: UnitRec) -> void:
	if rec != null and rec.tile.x >= 0 and rec.tile != tile \
		and units.get(rec.tile, null) == rec:
		# Goi lai ma quen remove_unit: don o cu de khong con 2 o cung giu 1 record.
		units[rec.tile] = null
	units[tile] = rec
	_reserved_tiles.erase(tile)
	if rec != null:
		rec.tile = tile
		sync_unit_watch(rec)
	unit_grid_changed.emit()


## Bo 1 record khoi luoi (khi unit da duoc keo ra / bi thu hoi)
func remove_unit(rec: UnitRec) -> void:
	if rec == null:
		return
	_unwatch_unit(rec)
	# Duong tat: record nho o cua no -> khoi phai quet ca luoi.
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


## Goi lai khi `rec.unit` vua duoc gan / go (UnitRec tu goi), hoac sau khi dat
## record vao luoi. Khong quet toan luoi moi frame: chi noi 1 signal theo o.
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


## O hien tai cua record (duong tat `rec.tile`, fallback quet khi can).
func _tile_of(rec: UnitRec) -> Vector2i:
	if rec == null:
		return Vector2i(-1, -1)
	if rec.tile.x >= 0 and units.get(rec.tile, null) == rec:
		return rec.tile
	for tile: Vector2i in units:
		if units[tile] == rec:
			return tile
	return Vector2i(-1, -1)


func _unwatch_unit(rec: UnitRec) -> void:
	if rec == null or not _tree_watches.has(rec):
		return
	var watch: Array = _tree_watches[rec]
	var node: Node = watch[0]
	var cb: Callable = watch[1]
	if is_instance_valid(node) and node.tree_exited.is_connected(cb):
		node.tree_exited.disconnect(cb)
	_tree_watches.erase(rec)


## Node that bi xoa truc tiep (khong qua UnitSpawner.despawn) -> nha o ngay,
## giong ep10. Chi nha khi node thuc su bi xoa, khong nha khi chi reparent.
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

## O nay da co unit chua (hoac dang bi giu cho do dang keo)?
func is_tile_occupied(tile: Vector2i) -> bool:
	return units.get(tile, null) != null or _reserved_tiles.has(tile)


func reserve_tile(tile: Vector2i) -> void:
	if not _reserved_tiles.has(tile):
		_reserved_tiles.append(tile)


func unreserve_tile(tile: Vector2i) -> void:
	_reserved_tiles.erase(tile)


func is_tile_reserved(tile: Vector2i) -> bool:
	return _reserved_tiles.has(tile)


func clear_reservations() -> void:
	_reserved_tiles.clear()


## Unit dang nam o o nay (null neu trong).
func get_unit_at(tile: Vector2i) -> UnitRec:
	return units.get(tile, null) as UnitRec

## Luoi da day chua?
func is_grid_full() -> bool:
	return units.keys().all(is_tile_occupied)

## O trong dau tien
func get_first_empty_tile() -> Vector2i:
	for tile: Vector2i in units:
		if not is_tile_occupied(tile):
			return tile
	return Vector2i(-1, -1)

## Toan bo unit dang nam trong luoi
func get_all_units() -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	for u in units.values():
		if u != null:
			out.append(u as UnitRec)
	return out
