class_name UnitGrid
extends Node2D
## Luoi o don gian: giu "o nao co unit, o nao trong".
## Copy logic tu bai giang autobattler (ep04), rut gon cho Bench.

signal unit_grid_changed

## So o theo 2 chieu (vd Vector2i(10, 2) = bench 10 o x 2 hang)
@export var size: Vector2i

var units: Dictionary

func _ready() -> void:
	units.clear()
	for i in size.x:
		for j in size.y:
			units[Vector2i(i, j)] = null
	

## Dat 1 unit vao o chi dinh (khong kiem tra trong/o hop le)
func add_unit(tile: Vector2i, unit: Node) -> void:
	units[tile] = unit
	unit_grid_changed.emit()

## Bo 1 o (khi unit da duoc keo ra)
func remove_unit(unit: Node) -> void:
	for tile: Vector2i in units:
		if units[tile] == unit:
			units[tile] = null
			unit_grid_changed.emit()
			break

## O nay da co unit chua?
func is_tile_occupied(tile: Vector2i) -> bool:
	return units.get(tile, null) != null

## Unit dang nam o o nay (null neu trong).
func get_unit_at(tile: Vector2i) -> Unit:
	return units.get(tile, null) as Unit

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
func get_all_units() -> Array[Node]:
	var out: Array[Node] = []
	for u in units.values():
		if u:
			out.append(u)
	return out
