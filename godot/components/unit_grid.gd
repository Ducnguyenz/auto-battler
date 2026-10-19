class_name UnitGrid
extends Node2D
## Luoi o don gian: giu "o nao co unit, o nao trong".
##
## Gia tri trong `units` la UnitRec (DU LIEU), khong phai node: unit tren ban duoc
## ve bang MultiMesh (components/unit_field.gd) — xem components/unit_rec.gd.
## Node that (scenes/unit/unit.tscn) de danh cho giai doan tran dau.

signal unit_grid_changed

## So o theo 2 chieu (vd Vector2i(10, 2) = bench 10 o x 2 hang)
@export var size: Vector2i

## Vector2i (o) -> UnitRec, hoac null neu o trong.
var units: Dictionary


func _ready() -> void:
	units.clear()
	for i in size.x:
		for j in size.y:
			units[Vector2i(i, j)] = null
	

## Dat 1 record vao o chi dinh (khong kiem tra trong/o hop le)
func add_unit(tile: Vector2i, rec: UnitRec) -> void:
	units[tile] = rec
	if rec != null:
		rec.tile = tile
	unit_grid_changed.emit()

## Bo 1 record khoi luoi (khi unit da duoc keo ra / bi thu hoi)
func remove_unit(rec: UnitRec) -> void:
	if rec == null:
		return
	# Duong tat: record nho o cua no -> khoi phai quet ca luoi.
	if rec.tile.x >= 0 and units.get(rec.tile, null) == rec:
		units[rec.tile] = null
		unit_grid_changed.emit()
		return
	for tile: Vector2i in units:
		if units[tile] == rec:
			units[tile] = null
			unit_grid_changed.emit()
			break

## O nay da co unit chua?
func is_tile_occupied(tile: Vector2i) -> bool:
	return units.get(tile, null) != null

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
