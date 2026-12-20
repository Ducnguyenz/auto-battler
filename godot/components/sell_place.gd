@tool
class_name SellPlace
extends Node2D
## Vùng bán unit — bán theo kiểu dữ liệu + mesh của dự án.
## Bản gốc dùng Area2D + CircleShape2D để biết con nào nằm trên cổng bán, nhưng dự án này unit trên bàn là dữ liệu vẽ bằng MultiMesh nên không có gì để Area2D "chạm" vào.
## Thay vào đó đo bằng hình học: khung thân con đang kéo (cùng khung bấm chuột 22x36 của UnitField) giao với hình chữ nhật của vùng bán — xem contains_record().
## Đang kéo -> UnitMover.drop_record() hỏi contains_record(rec) -> bán. Đang kéo + phím S -> bán ngay. Đang hover + phím S -> bán ngay (chỉ khi hover trong `bench_area`).
## Nhờ vậy không thêm node vật lý nào, và không phải nối signal cho từng unit.
## Vị trí + kích thước chỉnh ngay trong Inspector của node này: `position` + `zone_size` (+ `zone_offset`) là nguồn sự thật. Lúc chạy, _sync_area() đẩy chúng xuống `area`.
## Hiển thị dùng lại đúng 2 component của bench, chỉ đổi màu sang đỏ: SellUnitGrid (UnitGrid 1x1) + SellPlayArea (PlayArea), Highlights/SellTileHighlight + Highlights/SellAreaBorder.
## Giá bán: một ô gộp (Badge) gồm chữ "BÁN" + số vàng + đồng vàng, chỉ hiện khi có con đang kéo nằm trong vùng — xem _refresh_value_preview.
## Bán xong: hiệu ứng sell_burst.gd (con vật tan thành đồng vàng bay lên + số vàng vừa cộng), xem _spawn_burst.
## Cách dùng trong scene: gán `area`, `field`, `spawner`, `bench_area`, `player_stats`, `badge` + `price_label`.

## Phát ra sau khi bán xong (để HUD/shop sau này bắt vào, không bắt buộc).
signal unit_sold(rec: UnitRec, gold: int)
## Phát ra sau khi bán item xong (để HUD/shop cập nhật nếu cần).
signal item_sold(item: ItemInstance, gold: int)

@export_group("Links")
## Vùng bán: PlayArea chỉ để đo hình chữ nhật + vẽ viền. Thường là con của node này
## (`SellPlayArea`) để `position` của SellPlace kéo cả vùng theo.
## Không nằm trong `play_areas` của UnitMover — chỉ để bán, không để đặt.
@export var area: PlayArea
## Nguồn sự thật về "đang kéo con nào / đang hover con nào".
@export var field: UnitField
## Nơi thu hồi record khi bán.
@export var spawner: UnitSpawner
## Vùng được bán nhanh bằng phím khi chỉ hover (thường là bench).
## Đang kéo thì bán được ở mọi vùng. Để trống = tắt bán nhanh khi hover (vẫn bán được lúc đang kéo).
@export var bench_area: PlayArea

@export_group("Money")
## Ví tiền người chơi. Để trống = chỉ thu hồi unit, không cộng vàng.
@export var player_stats: PlayerStats

@export_group("Sounds")
## Âm thanh khi bán unit xong.
@export var sell_sound: AudioStream = AudioCues.SELL

@export_group("Sell Price Display")
## Ô gộp "BÁN + giá + đồng vàng": hiện ngay khi bắt đầu kéo, ẩn khi thả/huỷ kéo.
@export var badge: Control
## Label giá bán nằm trong `badge`.
@export var price_label: Label
## Căn ô giá bán theo chiều ngang: 0 = giữa vùng, 1 = sát mép trái, 2 = sát mép phải.
## Mặc định giữa vùng để không bị con đang kéo che chữ.
@export_enum("Center", "Left", "Right") var badge_align := 0
## Lệch thêm (pixel) so với chỗ căn — kéo lên/xuống nếu cần.
@export var badge_offset := Vector2.ZERO

@export_group("Sell Effect")
## Bật hiệu ứng unit tan thành đồng vàng bay lên.
@export var burst_enabled := true

@export_group("Zone Size")
## Kích thước vùng bán (pixel). Nguồn sự thật: lúc chạy, SellPlace đẩy số này
## xuống `area.tile_size` — chỉ cần chỉnh ở đây (+ `position` của node).
@export var zone_size := Vector2(96, 96) : set = _set_zone_size
## Đẩy vùng bán so với gốc node (pixel). Thường để (0,0).
@export var zone_offset := Vector2.ZERO : set = _set_zone_offset

@export_group("Editor Preview")
## Vẽ khung vùng bán trong editor 2D (chỉ để căn vị trí).
@export var preview_in_editor := true
## Ép vẽ xem trước cả khi không ở trong editor — chỉ để test riêng phần vẽ.
## Lúc chạy game luôn false.
@export var force_preview := false : set = _set_force_preview

@export_group("On/Off")
## Tắt = không bán được (cả kéo-thả lẫn phím): dùng khi vùng bán chưa mở khoá.
@export var active := true : set = _set_active

## Màu khung xem trước trong editor (đỏ — cùng màu với viền lúc chơi).
const PREVIEW_COLOR := Color(0.878431, 0.294118, 0.294118, 0.9)
## Lề hai bên khi canh ô giá bán sát mép trái/phải (pixel).
const BADGE_PAD := 10.0
## Ô giá bán khi con đang kéo nhưng chưa nằm trong vùng bán (chưa thả được) — mờ đi để phân biệt với lúc ở trong vùng (sáng lên, thả là bán thật).
const BADGE_DIM := Color(0.78, 0.78, 0.78, 0.62)


## Đồng bộ vùng bán xuống PlayArea và bật xử lý mỗi frame.
func _ready() -> void:
	# Chạy cả trong editor (@tool) để xem trước khung; nhưng lúc đó không sửa vào scene (xem _sync_area).
	_sync_area()
	_check_links()
	if not active:
		_hide_all()
	elif badge != null:
		badge.visible = false
		# Đặt sẵn cho đúng ngay từ đầu: nếu để (0,0) thì frame đầu tiên hiện ô sẽ nhảy về góc trái-trên của vùng rồi mới nhảy vào chỗ.
		_place_badge()


## Trong editor/preview: vẽ lại khung mỗi frame để sửa số trong Inspector thấy ngay.
func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or force_preview:
		# Editor (hoặc chế độ xem trước): vẽ lại khung mỗi frame, nên sửa số trong Inspector là thấy ngay (giống UnitSpawner._process).
		if preview_in_editor or force_preview:
			queue_redraw()
		return
	_refresh_value_preview()


## Bật `force_preview` từ test = bật luôn _process để vẽ lại (xem _draw).
func _set_force_preview(value: bool) -> void:
	force_preview = value
	if not is_inside_tree():
		return
	if value:
		set_process(true)
	queue_redraw()


# ---------------------------------------------------------------------------
# Hình học: con này có nằm trong vùng bán không
# ---------------------------------------------------------------------------
## Khung bấm chuột của một unit — giống UnitField.PICK_SIZE/PICK_OFFSET (AABB của CapsuleShape2D cũ).
## Dùng để biết con đang kéo có "nằm trên" vùng bán không: bản gốc dùng Area2D của cả thân unit chạm vào CircleShape2D của cổng bán, nên ở đây cũng lấy thân con (khung này) chứ không phải một góc chân.
const BODY_SIZE := Vector2(22, 36)
const BODY_OFFSET := Vector2(0, -18)


## Hình chữ nhật của vùng bán theo toạ độ thế giới — tính từ node này (`position` + `zone_offset` + `zone_size`), không phụ thuộc `area`.
func get_zone_rect() -> Rect2:
	return Rect2(to_global(zone_offset), zone_size)


## Điểm có nằm trong vùng bán không. Vùng đang tắt (`active = false`) -> luôn false, nên UnitMover sẽ xử lý như cũ (thả ra ngoài -> trả unit về chỗ cũ).
func contains(pos: Vector2, grow := 0.0) -> bool:
	if not active:
		return false
	var rect := get_zone_rect()
	if grow != 0.0:
		rect = rect.grow(grow)
	return rect.has_point(pos)


## Con đang kéo có nằm trên vùng bán không (thân con giao với vùng).
## Đây là phép thử mà UnitMover dùng khi thả — và cũng là điều kiện hiện ô giá bán, nên "thấy số vàng" và "thả là bán" luôn khớp nhau.
func contains_record(rec: UnitRec) -> bool:
	if not active or rec == null:
		return false
	var body := Rect2(rec.pos + BODY_OFFSET - BODY_SIZE * 0.5, BODY_SIZE)
	return get_zone_rect().intersects(body)


# ---------------------------------------------------------------------------
# Đẩy hình học xuống vùng bán (PlayArea chỉ để vẽ viền/ô sáng)
# ---------------------------------------------------------------------------
## Đồng bộ `position` + `zone_size` + `zone_offset` của node xuống `area`.
## Nhờ vậy Inspector của SellPlace là nguồn sự thật duy nhất: đổi vị trí/kích thước ở đây là cả vùng bán (viền đỏ + ô sáng + phép đo trúng) đổi theo.
## Trong editor thì không ghi vào node khác (tránh làm bẩn đồ "bị sửa" mỗi lần mở scene) — lúc đó khung xem trước _draw đã vẽ đúng rồi.
func _sync_area() -> void:
	if area == null or Engine.is_editor_hint() or not is_inside_tree():
		return
	if area.grid != null:
		# SellUnitGrid thường là con của node này -> chỉ cần đặt position local.
		# Nếu ai đó để nó ở chỗ khác thì đẩy theo toạ độ thế giới.
		if area.grid.get_parent() == self:
			area.grid.position = zone_offset
		else:
			area.grid.global_position = global_position + zone_offset
	area.tile_size = Vector2i(roundi(zone_size.x), roundi(zone_size.y))
	# Viền + ô sáng chỉ tính kích thước một lần lúc _ready -> bảo chúng tính lại.
	if area.area_border != null:
		area.area_border.refresh()
	if area.tile_highlighter != null:
		area.tile_highlighter.refresh()


## Đặt kích thước vùng bán (tối thiểu 1px mỗi chiều) rồi đồng bộ và vẽ lại.
func _set_zone_size(value: Vector2) -> void:
	# Nhỏ nhất 1 pixel: tile_size = 0 sẽ chia cho 0 trong PlayArea.
	zone_size = Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
	queue_redraw()
	_sync_area()


## Đặt độ lệch vùng bán so với gốc node rồi đồng bộ và vẽ lại.
func _set_zone_offset(value: Vector2) -> void:
	zone_offset = value
	queue_redraw()
	_sync_area()


# ---------------------------------------------------------------------------
# Bán unit
# ---------------------------------------------------------------------------
## Bán một record: cộng vàng cho người chơi + thu hồi record (mesh tự biến mất vì record không còn nằm trong lưới nào) + chạy hiệu ứng đồng vàng. Trả về true nếu bán được.
func sell(rec: UnitRec) -> bool:
	if not active or rec == null or rec.stats == null:
		return false
	var gold := _gold_value(rec)
	# Lấy hình dáng con vật trước khi thu hồi: sau đó record không còn được vẽ nữa.
	var snap := _snapshot(rec)
	var at := rec.pos
	if player_stats != null:
		player_stats.gold += gold
	if spawner != null:
		spawner.despawn(rec)
	_spawn_burst(at, snap, gold)
	SFXPlayer.play(sell_sound)
	if badge != null:
		badge.visible = false
	unit_sold.emit(rec, gold)
	return true


## Giá bán một con (giá = gold_cost × 3^(tier-1)).
func _gold_value(rec: UnitRec) -> int:
	if rec == null or rec.stats == null:
		return 0
	return rec.stats.get_gold_value()


## Ảnh chụp nhanh con vật (sheet + frame đang hiện) để vẽ lại thành hiệu ứng. Rỗng = không vẽ được (vẫn còn đồng vàng + số tiền).
func _snapshot(rec: UnitRec) -> Dictionary:
	if field == null:
		return {}
	return field.frame_snapshot(rec)


## Chạy hiệu ứng "tan thành đồng vàng" tại chỗ con vừa bán.
## Node hiệu ứng là con của SellPlace (vẽ sau Units nên nổi lên trên) và tự xoá mình sau ~0.9s (xem sell_burst.gd).
func _spawn_burst(at: Vector2, snap: Dictionary, gold: int) -> void:
	if not burst_enabled:
		return
	var fx := SellBurst.new()
	fx.name = "SellBurst"
	add_child(fx)
	fx.begin(to_local(at), snap, gold)


# ---------------------------------------------------------------------------
# Kéo / bán item (trang bị)
# ---------------------------------------------------------------------------
var _dragged_item: ItemInstance = null
var _dragged_item_gold := 0


## Bắt đầu kéo item từ ItemShopUI: hiện viền + ô giá bán với giá trị của item.
func begin_item_drag(stack: ItemInstance) -> void:
	if not active or stack == null or stack.item == null:
		return
	_dragged_item = stack
	_dragged_item_gold = maxi(stack.item.sell_value, 1)
	set_highlighters(true)
	if badge != null:
		badge.visible = true
		if price_label != null:
			price_label.text = str(_dragged_item_gold)
		_place_badge()
		var inside := contains(get_global_mouse_position(), 16.0)
		badge.modulate = Color.WHITE if inside else BADGE_DIM


## Cập nhật độ sáng của badge khi chuột di chuyển trong lúc kéo item.
func update_item_drag(mouse_global_pos: Vector2 = Vector2.ZERO) -> void:
	if _dragged_item == null or badge == null:
		return
	var check_pos := mouse_global_pos
	if check_pos == Vector2.ZERO:
		check_pos = get_global_mouse_position()
	var inside := contains(check_pos, 16.0)
	badge.modulate = Color.WHITE if inside else BADGE_DIM


## Kết thúc kéo item: tắt viền + ẩn ô giá bán.
func end_item_drag() -> void:
	_dragged_item = null
	_dragged_item_gold = 0
	set_highlighters(false)
	if badge != null:
		badge.visible = false


## Bán một item: cộng vàng cho người chơi + hiệu ứng SellBurst vàng bay + âm thanh bán.
func sell_item(stack: ItemInstance, at: Vector2 = Vector2.ZERO) -> bool:
	if not active or stack == null or stack.item == null:
		return false
	var gold := maxi(stack.item.sell_value, 1)
	if player_stats != null:
		player_stats.gold += gold
	var burst_pos := at
	if burst_pos == Vector2.ZERO or not get_zone_rect().grow(32.0).has_point(burst_pos):
		burst_pos = get_zone_rect().get_center()
	_spawn_burst(burst_pos, {}, gold)
	SFXPlayer.play(sell_sound)
	end_item_drag()
	item_sold.emit(stack, gold)
	return true


# ---------------------------------------------------------------------------
# Ô giá bán
# ---------------------------------------------------------------------------
## Canh ô giá bán: hiện ngay khi bắt đầu kéo một con (đang ở đâu cũng được -> người chơi biết bán được bao nhiêu trước khi quyết định thả), ẩn khi không kéo.
## Lúc đang ở trong vùng thì ô giá bán sáng lên; ở ngoài thì mờ đi (chưa thả được).
func _refresh_value_preview() -> void:
	if badge == null:
		return
	if _dragged_item != null:
		if not badge.visible:
			badge.visible = true
		if price_label != null:
			price_label.text = str(_dragged_item_gold)
		_place_badge()
		var m_pos := get_global_mouse_position()
		badge.modulate = Color.WHITE if contains(m_pos, 16.0) else BADGE_DIM
		return

	var r := _dragged_record()
	var dragging := active and r != null
	if badge.visible != dragging:
		badge.visible = dragging
	if not dragging:
		return
	if price_label != null:
		price_label.text = str(_gold_value(r))
	_place_badge()
	badge.modulate = Color.WHITE if contains_record(r) else BADGE_DIM


## Đặt ô giá bán trong vùng theo `badge_align` rồi lệch `badge_offset`.
## Vùng có thể đổi kích thước bất cứ lúc nào (Inspector) nên không thể đặt cứng toạ độ trong scene.
## Gọi mỗi frame lúc đang hiện: số trong `price_label` đổi (1 -> 2 chữ số) thì ô tự canh lại, không bị lệch.
func _place_badge() -> void:
	var size := badge.get_combined_minimum_size()
	var x := (zone_size.x - size.x) * 0.5
	match badge_align:
		1:
			x = BADGE_PAD
		2:
			x = zone_size.x - size.x - BADGE_PAD
	var spot := zone_offset + Vector2(x, (zone_size.y - size.y) * 0.5) + badge_offset
	# Làm tròn về pixel nguyên: chữ pixel font không bị nhoè.
	badge.position = spot.round()


## Con đang kéo (null = không kéo). Lúc kéo thì field đã bỏ hover (xem UnitField._update_hover).
func _dragged_record() -> UnitRec:
	if field == null:
		return null
	return field.drag_record()


# ---------------------------------------------------------------------------
# Bán nhanh bằng phím (S)
# ---------------------------------------------------------------------------
## Phím S: bán nhanh con đang kéo, hoặc con đang hover trong bench.
func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not active:
		return
	if not event.is_action_pressed("quick_sell"):
		return
	var r := _quick_sell_record()
	if r == null:
		return
	var was_dragging := field.drag_record() == r
	if not sell(r):
		return
	if was_dragging:
		# Unit đã bị bán/despawn; chỉ dọn lớp kéo, để thả chuột sau đó không drop lại record đã bán.
		field.abort_drag()
	get_viewport().set_input_as_handled()


## Con được bán bằng phím S:
##   - đang kéo -> luôn bán được (không cần bench, không cần thả vào vùng bán)
##   - đang hover -> chỉ bán khi con nằm trong `bench_area` (tránh bán nhầm con đã xếp trận khi chỉ đi chuột qua)
## Để trống `bench_area` = không bán nhanh khi hover (vẫn bán được lúc kéo).
func _quick_sell_record() -> UnitRec:
	if field == null:
		return null
	var dragged := field.drag_record()
	if dragged != null:
		return dragged
	if bench_area == null:
		return null
	var r := field.hover_record()
	if r == null or r.area != bench_area:
		return null
	return r


# ---------------------------------------------------------------------------
# Viền (dùng chung với arena/bench — UnitMover gọi)
# ---------------------------------------------------------------------------
## Bật/tắt viền vùng + ô vùng bán. UnitMover gọi cùng lúc với arena/bench nên 3 vùng luôn đồng bộ (xem UnitMover._set_highlighters).
func set_highlighters(enabled: bool) -> void:
	if area == null:
		return
	var on := enabled and active
	if area.area_border != null:
		area.area_border.enabled = on
	if area.tile_highlighter != null:
		area.tile_highlighter.enabled = on


## Bật/tắt vùng bán; tắt thì ẩn toàn bộ viền và ô giá bán.
func _set_active(value: bool) -> void:
	active = value
	if not is_inside_tree():
		return  # chua _ready: _ready se ap dung lai
	if not active:
		_hide_all()


## Tắt viền và ẩn ô giá bán.
func _hide_all() -> void:
	set_highlighters(false)
	if badge != null:
		badge.visible = false
	_dragged_item = null
	_dragged_item_gold = 0


# ---------------------------------------------------------------------------
# Kiểm tra liên kết (chỉ cảnh báo, không chặn chạy)
# ---------------------------------------------------------------------------
## Kiểm tra các liên kết bắt buộc đã gán chưa, cảnh báo nếu thiếu (không chặn chạy).
func _check_links() -> void:
	if area != null and area.grid == null:
		push_warning("SellPlace: vung ban (%s) chua gan `grid` -> khong do duoc vien/o sang." % area.name)
	if area != null and (area.area_border == null or area.tile_highlighter == null):
		push_warning("SellPlace: vung ban (%s) chua gan `area_border` / `tile_highlighter` -> khong sang vien duoc." % area.name)
	if field == null:
		push_warning("SellPlace: chua gan `field` -> khong biet con nao dang keo/hover.")


# ---------------------------------------------------------------------------
# Xem trước trong editor
# ---------------------------------------------------------------------------
## Chỉ trong editor/preview: vẽ khung vùng bán để canh vị trí.
func _draw() -> void:
	if not (Engine.is_editor_hint() or force_preview) or not preview_in_editor:
		return
	var r := Rect2(zone_offset, zone_size)
	draw_rect(r, PREVIEW_COLOR, false, 1.5)
	# 2 đường chéo mờ cho dễ thấy khung khi nằm đè lên hoạ tiết bản đồ.
	var faint := Color(PREVIEW_COLOR.r, PREVIEW_COLOR.g, PREVIEW_COLOR.b, 0.22)
	draw_line(r.position, r.end, faint, 1.0)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), faint, 1.0)
