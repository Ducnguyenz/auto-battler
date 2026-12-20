class_name UnitMover
extends Node
## Điều khiển kéo/thả unit giữa các PlayArea (arena, bench…).
## Gom toàn bộ logic di chuyển vào một chỗ để sau này thêm luật mới chỉ sửa ở đây.
## Đơn vị làm việc là UnitRec (dữ liệu), không phải node: unit trên bàn được vẽ bằng MultiMesh (unit_field.gd) nên UnitField gọi vào đây:
##   bắt đầu kéo -> begin_drag(rec); thả chuột -> drop_record(rec, vị trí lúc bắt đầu kéo); huỷ (chuột phải/Esc) -> cancel_drag(rec, vị trí lúc bắt đầu kéo).
## PlayArea của mình extends Node2D (arena đã bake thành ảnh) nên dùng toàn học tile thủ công thay vì TileMapLayer.
## Nhiều PlayArea chồng nhau -> vùng `priority` cao hơn được ưu tiên. Thả vào `sell_place` -> bán unit (xem sell_place.gd); vùng bán không nằm trong `play_areas`.
## Quy ước chỉ số vùng theo thứ tự `play_areas`: -1 = không vào vùng nào -> không đặt được, coi như huỷ kéo; 0 = play_areas[0] (arena); 1 = play_areas[1] (bench)…

## Các vùng lưới mover quản lý (arena, bench…).
@export var play_areas: Array[PlayArea] = []
## Phase của ván. Đang BATTLE thì không cho kéo unit từ bench vào arena.
## UnitSpawner tự tạo và gắn resource này lúc chạy (xem `_setup_game_state`).
@export var game_state: GameState

## Âm khi đặt unit xuống ô / trả về chỗ cũ.
@export var unit_place_sound: AudioStream = AudioCues.UNIT_PLACE

## Chỉ số "không thuộc vùng nào" (chuột không ở arena lẫn bench).
const NO_AREA := -1

## Giữ ô xuất phát của unit đang kéo để tránh việc unit mới sinh/mua chiếm mất ô đang kéo.
var dragged_record: UnitRec = null
var drag_origin_area: PlayArea = null
var drag_origin_tile: Vector2i = Vector2i(-1, -1)

@export_group("Sell Unit")
## Vùng bán: thả unit trong vùng này = bán (thu hồi + cộng vàng), không đặt xuống lưới.
## Phải kiểm tra trước nhánh NO_AREA: vùng bán nằm ngoài arena/bench nên
## theo luật cũ sẽ bị coi là "thả ra ngoài" -> trả unit về chỗ cũ.
## Để trống = không bán bằng kéo-thả (vẫn bán nhanh được nếu vùng bán tự nhận phím).
@export var sell_place: SellPlace

@export_group("Snap Motion")
## Thời gian trượt khi snap / đổi chỗ / trả về chỗ cũ (giây). 0 = nhảy tức thì.
@export_range(0.0, 1.0, 0.01, "suffix:s") var snap_duration := 0.05
## Độ nhấc lên giữa đường bay (pixel) -> cảm giác nhảy lên rồi rơi xuống.
## 0 = bay thẳng. Ví dụ 8–14 cho độ "nảy" nhẹ.
@export_range(0.0, 64.0, 1.0, "suffix:px") var snap_arc := 0.0


## Bật/tắt viền (ô + cả khu) của mọi vùng. Viền chỉ hiện khi đang kéo một unit; vùng bán cũng bật/tắt theo.
func _set_highlighters(enabled: bool) -> void:
	for i in play_areas.size():
		var area: PlayArea = play_areas[i]
		# Trong trận, arena đã khoá (quân arena tạm gỡ khỏi lưới). Kéo quân bench chỉ sáng ô bench, không sáng viền arena gây hiểu nhầm.
		if enabled and _is_battling() and i == 0:
			continue
		if area.tile_highlighter:
			area.tile_highlighter.enabled = enabled
		if area.area_border:
			area.area_border.enabled = enabled
	if sell_place != null:
		sell_place.set_highlighters(enabled)


## Tắt toàn bộ viền highlight lúc khởi động.
func _ready() -> void:
	_set_highlighters(false)


## Kiểm tra có unit đang được kéo hay không.
func is_dragging() -> bool:
	return dragged_record != null


## Ô này có đang bị giữ chỗ cho unit đang kéo không.
func is_tile_reserved(area: PlayArea, tile: Vector2i) -> bool:
	return dragged_record != null and area == drag_origin_area and tile == drag_origin_tile


## Nhả chỗ đã giữ của unit đang kéo và xoá trạng thái kéo.
func _clear_drag_reservation() -> void:
	if drag_origin_area != null and is_instance_valid(drag_origin_area) \
			and drag_origin_area.grid != null and drag_origin_tile.x >= 0:
		drag_origin_area.grid.unreserve_tile(drag_origin_tile)
	dragged_record = null
	drag_origin_area = null
	drag_origin_tile = Vector2i(-1, -1)


## Bắt đầu kéo: bật viền + nhả ô cũ (để tìm ô mới) + giữ chỗ ô cũ để không bị chiếm.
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


## Huỷ kéo: tắt viền + trả về chỗ cũ.
func cancel_drag(rec: UnitRec, starting_position: Vector2) -> void:
	_set_highlighters(false)
	reset_record_to_starting_position(starting_position, rec)


## Kết thúc highlight khi record đã bị thu hồi từ bên ngoài (bán nhanh lúc kéo). Không đưa record về chỗ cũ vì nó đã bán/despawn.
func end_drag_after_sell() -> void:
	_set_highlighters(false)
	_clear_drag_reservation()


## Thả: tắt viền, bán nếu thả vào vùng bán, đổi chỗ nếu ô đích đã có unit, rồi đặt.
func drop_record(rec: UnitRec, starting_position: Vector2) -> void:
	_set_highlighters(false)
	if rec == null:
		_clear_drag_reservation()
		return

	# Vùng bán: thả trong vùng bán -> bán luôn, không đặt xuống lưới.
	if sell_place != null and sell_place.contains_record(rec):
		_clear_drag_reservation()
		sell_place.sell(rec)
		return

	var drop_index := get_play_area_index_for_position(rec.pos)

	# -1 = chuột không ở arena lẫn bench -> không đặt được, coi như huỷ kéo (trả unit về chỗ cũ).
	if drop_index == NO_AREA:
		reset_record_to_starting_position(starting_position, rec)
		return

	var drop_area := play_areas[drop_index]
	var drop_tile := drop_area.get_tile_from_global(rec.pos)
	var origin_index := get_play_area_index_for_position(starting_position)

	# Đang đánh: bench -> arena bị chặn (phải xếp quân ở phase chuẩn bị). Arena -> bench vẫn cho phép.
	if _is_battling() and origin_index == 1 and drop_index == 0:
		reset_record_to_starting_position(starting_position, rec)
		return

	# Xoá giữ chỗ ô cũ trước khi sắp xếp
	_clear_drag_reservation()

	# Đổi chỗ: ô đích đã có unit khác và biết chỗ xuất phát -> đẩy nó về chỗ cũ.
	if origin_index != NO_AREA:
		var origin_area := play_areas[origin_index]
		var origin_tile := origin_area.get_tile_from_global(starting_position)
		var other := drop_area.get_unit_at(drop_tile)
		if other != null and other != rec and origin_area.is_tile_in_bounds(origin_tile):
			_move_record(other, origin_area, origin_tile, starting_position)

	_move_record(rec, drop_area, drop_tile, starting_position)
	SFXPlayer.play(unit_place_sound)



## Đang ở phase trận đấu không.
func _is_battling() -> bool:
	return game_state != null and game_state.current_phase == GameState.Phase.BATTLE


## Chỉ số vùng lưới chứa một điểm thế giới: -1 = không vào arena lẫn bench -> NO_AREA; 0 = play_areas[0] (arena); 1 = play_areas[1] (bench)…
## Nhiều vùng chồng nhau -> vùng `priority` cao hơn thắng.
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


## Vùng lưới chứa một điểm thế giới, hoặc null nếu điểm đó ra ngoài mọi vùng.
func get_play_area_for_position(pos: Vector2) -> PlayArea:
	var index := get_play_area_index_for_position(pos)
	if index == NO_AREA:
		return null
	return play_areas[index]


## Bỏ record khỏi mọi lưới. Bắt buộc trước khi đặt vào lưới khác, nếu không record đổi vùng sẽ còn nằm lại ("bóng ma") trong lưới cũ.
func _clear_from_all_areas(rec: UnitRec) -> void:
	for area: PlayArea in play_areas:
		if area != null:
			area.free_slot_for(rec)


## Cửa duy nhất để đặt một record vào một ô: dọn lưới cũ -> đăng ký lưới đích -> trượt tới. `instant = true` đặt ngay (dùng lúc khởi tạo, không chờ hiệu ứng bay).
func _move_record(rec: UnitRec, area: PlayArea, tile: Vector2i, fallback: Vector2, instant := false) -> void:
	if rec == null or area == null:
		return
	_clear_from_all_areas(rec)
	var target := area.place_request(rec, area.get_global_from_tile(tile), fallback)
	rec.slide_to(target, 0.0 if instant else snap_duration, snap_arc)


## Trả record về chỗ cũ: trượt về ô cũ + đăng ký lại vào lưới của vùng đó.
## Nếu vị trí cũ bị chiếm ngoài ý muốn thì fallback vào ô trống gần nhất thay vì làm mất unit khỏi lưới.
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
