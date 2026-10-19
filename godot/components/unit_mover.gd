class_name UnitMover
extends Node
## Dieu khien keo/tha unit giua cac PlayArea (arena, bench...).
## Gop TOAN BO logic di chuyen vao 1 cho — theo UnitMover cua bai giang
## autobattler (season1_episode_05), de sau nay them luat moi chi sua o day.
##
## Khac ban goc (vi du an cua minh khac):
##  - PlayArea cua minh extends Node2D (arena da BAKE thanh anh), khong phai
##    TileMapLayer -> khong co local_to_map(), dung toan hoc tile thu cong.
##  - Unit KHONG bi reparent vao UnitGrid; PlayArea tu lo toan hoc snap.
##  - Nhieu PlayArea chong nhau -> vung co `priority` cao hon duoc uu tien.
##
## Quy uoc CHI SO vung (giong ep5), theo thu tu `play_areas`:
##   -1 = khong vao vung nao   ->  KHONG dat duoc, coi nhu huy keo
##    0 = play_areas[0] (arena)
##    1 = play_areas[1] (bench) ...
##
## Cach dung:
##   1. Them node UnitMover vao scene, gan `play_areas` = cac PlayArea.
##   2. Moi Unit phai nam trong group "units".
##   3. Unit sinh ra luc runtime -> goi setup_unit(unit).

## Cac vung luoi do mover quan ly (arena, bench...).
@export var play_areas: Array[PlayArea] = []

## Chi so "khong thuoc vung nao" (chuot khong o arena lan bench).
const NO_AREA := -1

@export_group("Snap Motion")
## Thoi gian truot khi snap / doi cho / tra ve cho cu (giay). 0 = nhay tuc thi.
@export_range(0.0, 1.0, 0.01, "suffix:s") var snap_duration := 0.05
## Do nhac len giua duong bay (pixel) -> cam giac nhay len roi roi xuong.
## 0 = bay thang. Vd 8-14 cho hoi "nay" nhe.
@export_range(0.0, 64.0, 1.0, "suffix:px") var snap_arc := 0.0


## Bat/tat vien (o + ca khu) cua MOI vung. UnitMover goi cai nay — vien chi hien
## khi dang keo 1 unit, giong bai giang ep5.
func _set_highlighters(enabled: bool) -> void:
	for area: PlayArea in play_areas:
		if area.tile_highlighter:
			area.tile_highlighter.enabled = enabled
		if area.area_border:
			area.area_border.enabled = enabled


func _ready() -> void:
	_set_highlighters(false)
	_register_existing_units()
	for node in get_tree().get_nodes_in_group("units"):
		setup_unit(node as Unit)


## Noi signal keo/tha cua 1 unit vao mover. Goi cho unit sinh ra luc runtime
## (ke ca unit lay tu pool) — goi lai nhieu lan cung khong noi trung.
func setup_unit(unit: Unit) -> void:
	if unit == null or unit.drag_and_drop == null:
		return
	var d := unit.drag_and_drop
	if not d.drag_started.is_connected(_on_unit_drag_started.bind(unit)):
		d.drag_started.connect(_on_unit_drag_started.bind(unit))
	if not d.drag_canceled.is_connected(_on_unit_drag_canceled.bind(unit)):
		d.drag_canceled.connect(_on_unit_drag_canceled.bind(unit))
	if not d.dropped.is_connected(_on_unit_dropped.bind(unit)):
		d.dropped.connect(_on_unit_dropped.bind(unit))


## Ngung quan ly 1 unit (khi unit bi thu hoi ve pool — xem UnitSpawner.despawn_unit):
## tra o luoi lai + ngat signal, de unit nam trong pool khong con dinh gi toi arena.
func forget_unit(unit: Unit) -> void:
	if unit == null:
		return
	_clear_from_all_areas(unit)
	if unit.drag_and_drop == null:
		return
	var d := unit.drag_and_drop
	if d.drag_started.is_connected(_on_unit_drag_started.bind(unit)):
		d.drag_started.disconnect(_on_unit_drag_started.bind(unit))
	if d.drag_canceled.is_connected(_on_unit_drag_canceled.bind(unit)):
		d.drag_canceled.disconnect(_on_unit_drag_canceled.bind(unit))
	if d.dropped.is_connected(_on_unit_dropped.bind(unit)):
		d.dropped.disconnect(_on_unit_dropped.bind(unit))


## Dang ky cac unit dat san trong scene vao luoi cua vung chua no.
## Neu khong lam, o do bi coi la TRONG -> tha unit khac len se chong nhau.
func _register_existing_units() -> void:
	for node in get_tree().get_nodes_in_group("units"):
		var unit := node as Unit
		var area := get_play_area_for_position(unit.global_position)
		if area:
			_move_unit(unit, area, area.get_tile_from_global(unit.global_position), unit.global_position, true)


## CHI SO vung luoi chua 1 diem the gioi (giong ep5):
##   -1  = khong vao arena lan bench   ->  NO_AREA
##    0  = play_areas[0] (arena)
##    1  = play_areas[1] (bench) ...
## Nhieu vung chong nhau -> vung `priority` cao hon thang.
func get_play_area_index_for_position(pos: Vector2) -> int:
	var best_index := NO_AREA
	var best_priority := 0
	for i in play_areas.size():
		var area: PlayArea = play_areas[i]
		if not area.get_area_rect().has_point(pos):
			continue
		if best_index == NO_AREA or area.priority > best_priority:
			best_index = i
			best_priority = area.priority
	return best_index


## Vung luoi chua 1 diem the gioi, hoac null neu diem do ra ngoai moi vung.
func get_play_area_for_position(pos: Vector2) -> PlayArea:
	var index := get_play_area_index_for_position(pos)
	if index == NO_AREA:
		return null
	return play_areas[index]


## Bo unit khoi MOI luoi. Bat buoc truoc khi dat vao luoi khac, neu khong unit
## doi vung se con nam lai ("bong ma") trong luoi cu.
func _clear_from_all_areas(unit: Unit) -> void:
	for area: PlayArea in play_areas:
		area.free_slot_for(unit)


## CUA DUY NHAT de dat 1 unit vao 1 o: don luoi cu -> dang ky luoi dich -> truot toi.
## `instant = true` dat ngay (dung luc khoi tao, khong cho hieu ung bay).
func _move_unit(unit: Unit, area: PlayArea, tile: Vector2i, fallback: Vector2, instant := false) -> void:
	_clear_from_all_areas(unit)
	var target := area.place_request(unit, area.get_global_from_tile(tile), fallback)
	unit.glide_to(target, 0.0 if instant else snap_duration, snap_arc)


## Tra unit ve cho cu: truot ve o cu + dang ky lai vao luoi cua vung do.
## (Truoc day unit.gd quen dang ky lai -> sau khi huy keo, o cu bi coi la trong.)
func reset_unit_to_starting_position(starting_position: Vector2, unit: Unit) -> void:
	var area := get_play_area_for_position(starting_position)
	if area == null:
		_clear_from_all_areas(unit)
		unit.glide_to(starting_position, snap_duration, snap_arc)
		return
	_move_unit(unit, area, area.get_tile_from_global(starting_position), starting_position)


func _on_unit_drag_started(unit: Unit) -> void:
	_set_highlighters(true)
	# Nha cho o MOI vung (unit co the doi tu arena sang bench va nguoc lai).
	_clear_from_all_areas(unit)


func _on_unit_drag_canceled(starting_position: Vector2, unit: Unit) -> void:
	_set_highlighters(false)
	reset_unit_to_starting_position(starting_position, unit)


func _on_unit_dropped(starting_position: Vector2, unit: Unit) -> void:
	_set_highlighters(false)

	var drop_index := get_play_area_index_for_position(unit.global_position)

	# -1 = chuot KHONG o arena lan bench -> khong dat duoc, coi nhu HUY KEO
	# (dung logic ep5: tra unit ve cho cu).
	if drop_index == NO_AREA:
		reset_unit_to_starting_position(starting_position, unit)
		return

	var drop_area := play_areas[drop_index]
	var drop_tile := drop_area.get_tile_from_global(unit.global_position)

	# DOI CHO: o dich da co unit khac VA biet cho xuat phat -> day no ve cho cu.
	var origin_index := get_play_area_index_for_position(starting_position)
	if origin_index != NO_AREA:
		var origin_area := play_areas[origin_index]
		var origin_tile := origin_area.get_tile_from_global(starting_position)
		var other := drop_area.get_unit_at(drop_tile)
		if other != null and other != unit and origin_area.is_tile_in_bounds(origin_tile):
			_move_unit(other, origin_area, origin_tile, starting_position)

	_move_unit(unit, drop_area, drop_tile, starting_position)
