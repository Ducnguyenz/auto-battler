class_name UnitMover
extends Node
## Dieu khien keo/tha unit giua cac PlayArea (arena, bench...).
## Gop TOAN BO logic di chuyen vao 1 cho — theo UnitMover cua bai giang
## autobattler (season1_episode_05), de sau nay them luat moi chi sua o day.
##
## Don vi lam viec la UnitRec (du lieu), KHONG phai node: unit tren ban duoc ve
## bang MultiMesh (components/unit_field.gd). Vi vay mover khong con noi signal
## cua DragAndDrop nhu ban cu, ma do UnitField goi:
##   UnitField bat dau keo  -> begin_drag(rec)
##   tha chuot             -> drop_record(rec, vi_tri_luc_bat_dau_keo)
##   huy (chuot phai/Esc)   -> cancel_drag(rec, vi_tri_luc_bat_dau_keo)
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
## LUAT THEM (ep7): tha vao `sell_place` -> BAN unit (xem components/sell_place.gd).
## Vung ban KHONG nam trong `play_areas` (no khong phai vung dat) nen khong lam xao
## tron y nghia chi so vung o tren.

## Cac vung luoi do mover quan ly (arena, bench...).
@export var play_areas: Array[PlayArea] = []
## Phase cua van. Dang BATTLE thi khong cho keo unit tu bench vao arena.
## UnitSpawner tu tao va gan resource nay luc chay (xem _setup_game_state).
@export var game_state: GameState

## Am khi dat unit xuong o / tra ve cho cu. Tam dung touch_ground.
@export var unit_place_sound: AudioStream = AudioCues.UNIT_PLACE

## Chi so "khong thuoc vung nao" (chuot khong o arena lan bench).
const NO_AREA := -1

## S02E15 Bugfix 4: Giu o xuat phat cua unit dang keo
## de tranh viec unit moi duoc sinh/mua chiem mat o dang keo.
var dragged_record: UnitRec = null
var drag_origin_area: PlayArea = null
var drag_origin_tile: Vector2i = Vector2i(-1, -1)

@export_group("Ban unit (ep7)")
## Vung ban: THA unit trong vung nay = BAN (thu hoi + cong vang), khong dat xuong luoi.
## Phai kiem tra TRUOC nhanh NO_AREA ben duoi: vung ban nam NGOAI arena/bench nen
## theo luat cu se bi coi la "tha ra ngoai" -> tra unit ve cho cu.
## Bo trong = khong ban bang keo tha (van ban nhanh duoc neu vung ban tu nhan phim).
@export var sell_place: SellPlace

@export_group("Snap Motion")
## Thoi gian truot khi snap / doi cho / tra ve cho cu (giay). 0 = nhay tuc thi.
@export_range(0.0, 1.0, 0.01, "suffix:s") var snap_duration := 0.05
## Do nhac len giua duong bay (pixel) -> cam giac nhay len roi roi xuong.
## 0 = bay thang. Vd 8-14 cho hoi "nay" nhe.
@export_range(0.0, 64.0, 1.0, "suffix:px") var snap_arc := 0.0


## Bat/tat vien (o + ca khu) cua MOI vung. UnitMover goi cai nay — vien chi hien
## khi dang keo 1 unit, giong bai giang ep5. Vung ban (ep7) cung bat/tat theo.
func _set_highlighters(enabled: bool) -> void:
	for i in play_areas.size():
		var area: PlayArea = play_areas[i]
		# Trong tran, arena da khoa (quan arena tam go khoi luoi). Keo quan
		# bench chi sang o bench, khong sang vien arena gay hieu nham.
		if enabled and _is_battling() and i == 0:
			continue
		if area.tile_highlighter:
			area.tile_highlighter.enabled = enabled
		if area.area_border:
			area.area_border.enabled = enabled
	if sell_place != null:
		sell_place.set_highlighters(enabled)


func _ready() -> void:
	_set_highlighters(false)


## Kiem tra co unit dang duoc keo hay khong.
func is_dragging() -> bool:
	return dragged_record != null


## O nay co dang bi giu cho cho unit dang keo khong.
func is_tile_reserved(area: PlayArea, tile: Vector2i) -> bool:
	return dragged_record != null and area == drag_origin_area and tile == drag_origin_tile


func _clear_drag_reservation() -> void:
	if drag_origin_area != null and is_instance_valid(drag_origin_area) \
			and drag_origin_area.grid != null and drag_origin_tile.x >= 0:
		drag_origin_area.grid.unreserve_tile(drag_origin_tile)
	dragged_record = null
	drag_origin_area = null
	drag_origin_tile = Vector2i(-1, -1)


## Bat dau keo: bat vien + nha o cu (de tim o moi) + giu cho o cu de khong bi chiem.
func begin_drag(rec: UnitRec) -> void:
	if rec == null:
		return
	_set_highlighters(true)
	dragged_record = rec
	drag_origin_area = rec.area
	drag_origin_tile = rec.tile
	_clear_from_all_areas(rec)
	if drag_origin_area != null and drag_origin_area.grid != null and drag_origin_tile.x >= 0:
		drag_origin_area.grid.reserve_tile(drag_origin_tile)


## Huy keo: tat vien + tra ve cho cu.
func cancel_drag(rec: UnitRec, starting_position: Vector2) -> void:
	_set_highlighters(false)
	reset_record_to_starting_position(starting_position, rec)


## Ket thuc highlight khi record da bi thu hoi tu ben ngoai (quick sell luc keo).
## Khong dua record ve cho cu vi no da ban/despawn.
func end_drag_after_sell() -> void:
	_set_highlighters(false)
	_clear_drag_reservation()


## Tha: tat vien, ban neu tha vao vung ban, doi cho neu o dich da co unit, roi dat.
func drop_record(rec: UnitRec, starting_position: Vector2) -> void:
	_set_highlighters(false)
	if rec == null:
		_clear_drag_reservation()
		return

	# VUNG BAN (ep7): tha trong vung ban -> ban luon, khong dat xuong luoi.
	if sell_place != null and sell_place.contains_record(rec):
		_clear_drag_reservation()
		sell_place.sell(rec)
		return

	var drop_index := get_play_area_index_for_position(rec.pos)

	# -1 = chuot KHONG o arena lan bench -> khong dat duoc, coi nhu HUY KEO
	# (dung logic ep5: tra unit ve cho cu).
	if drop_index == NO_AREA:
		reset_record_to_starting_position(starting_position, rec)
		return

	var drop_area := play_areas[drop_index]
	var drop_tile := drop_area.get_tile_from_global(rec.pos)
	var origin_index := get_play_area_index_for_position(starting_position)

	# Dang danh: bench -> arena bi chan (phai xep quan o phase chuan bi).
	# Arena -> bench van cho phep, giong bai giang.
	if _is_battling() and origin_index == 1 and drop_index == 0:
		reset_record_to_starting_position(starting_position, rec)
		return

	# Xoa giu cho o cu truoc khi sap xep
	_clear_drag_reservation()

	# DOI CHO: o dich da co unit khac VA biet cho xuat phat -> day no ve cho cu.
	if origin_index != NO_AREA:
		var origin_area := play_areas[origin_index]
		var origin_tile := origin_area.get_tile_from_global(starting_position)
		var other := drop_area.get_unit_at(drop_tile)
		if other != null and other != rec and origin_area.is_tile_in_bounds(origin_tile):
			_move_record(other, origin_area, origin_tile, starting_position)

	_move_record(rec, drop_area, drop_tile, starting_position)
	SFXPlayer.play(unit_place_sound)



func _is_battling() -> bool:
	return game_state != null and game_state.current_phase == GameState.Phase.BATTLE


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
		if area == null:
			continue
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


## Bo record khoi MOI luoi. Bat buoc truoc khi dat vao luoi khac, neu khong record
## doi vung se con nam lai ("bong ma") trong luoi cu.
func _clear_from_all_areas(rec: UnitRec) -> void:
	for area: PlayArea in play_areas:
		if area != null:
			area.free_slot_for(rec)


## CUA DUY NHAT de dat 1 record vao 1 o: don luoi cu -> dang ky luoi dich -> truot toi.
## `instant = true` dat ngay (dung luc khoi tao, khong cho hieu ung bay).
func _move_record(rec: UnitRec, area: PlayArea, tile: Vector2i, fallback: Vector2, instant := false) -> void:
	if rec == null or area == null:
		return
	_clear_from_all_areas(rec)
	var target := area.place_request(rec, area.get_global_from_tile(tile), fallback)
	rec.slide_to(target, 0.0 if instant else snap_duration, snap_arc)


## Tra record ve cho cu: truot ve o cu + dang ky lai vao luoi cua vung do.
## S02E15 Bugfix 5: Neu vi tri cu bi chiem ngoai y muon thi fallback vao o trong
## gan nhat thay vi lam mat unit (detach) khoi luoi.
func reset_record_to_starting_position(starting_position: Vector2, rec: UnitRec) -> void:
	if rec == null:
		_clear_drag_reservation()
		return
	_clear_drag_reservation()
	var area := get_play_area_for_position(starting_position)
	if area == null:
		_clear_from_all_areas(rec)
		rec.slide_to(starting_position, snap_duration, snap_arc)
		SFXPlayer.play(unit_place_sound)
		return
	var origin_tile := area.get_tile_from_global(starting_position)
	if not area.is_tile_occupied(origin_tile):
		_move_record(rec, area, origin_tile, starting_position)
	else:
		var empty_tile := area.grid.get_first_empty_tile() if area.grid != null else Vector2i(-1, -1)
		if empty_tile.x >= 0:
			_move_record(rec, area, empty_tile, starting_position)
		else:
			var fallback_placed := false
			for other_area: PlayArea in play_areas:
				if other_area != null and other_area != area and other_area.grid != null and not other_area.grid.is_grid_full():
					var other_tile := other_area.grid.get_first_empty_tile()
					if other_tile.x >= 0:
						_move_record(rec, other_area, other_tile, other_area.get_global_from_tile(other_tile))
						fallback_placed = true
						break
			if not fallback_placed:
				_move_record(rec, area, origin_tile, starting_position)
	SFXPlayer.play(unit_place_sound)
