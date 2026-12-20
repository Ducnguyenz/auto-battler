class_name UnitRec
extends RefCounted
## Một unit trên bàn = dữ liệu, không phải node.
## Giai đoạn này unit chỉ cần "có mặt + hiện đúng animation + kéo-thả được" nên chưa cần thực thể thật (Area2D + Collision + thanh HP/mana + _process riêng từng con).
## Hiển thị do UnitField vẽ bằng MultiMesh; vị trí/ô/trạng thái nằm ở đây. Dữ liệu trận đấu là BattleUnitData (cùng là RefCounted, không tạo node).
## Vòng đời: UnitSpawner.spawn_unit() tạo record + xếp vào ô trống -> UnitGrid giữ record theo ô -> UnitField vẽ mesh/bắt hover-kéo -> UnitMover đổi chỗ/snap/đổi `pos` -> UnitSpawner.despawn(rec) bỏ khỏi lưới.

## Số thứ tự (tăng dần) — để đọc log / dùng làm id khi cần.
var id := 0
var stats: UnitStats

## Vùng đang giữ record (null = đang bị kéo ra khỏi mọi vùng).
var area: PlayArea
## Ô trong lưới của `area` (INVALID nếu không thuộc vùng nào).
var tile := Vector2i(-1, -1)

## Vị trí hiện tại (toạ độ thế giới) — "vị trí sự thật": mesh vẽ theo đây, nên trượt/snap/đổi chỗ chỉ cần đổi `pos`.
var pos := Vector2.ZERO

## Lật ngược hình (flip_h của skin cũ).
var flip := false
## Tên animation đang chạy (khoá vào đồng hồ chung UnitAnim theo (sheet, anim)).
var anim := "idle"
## Đang được chuột trỏ (chỉ để vẽ viền).
var hovering := false
## Lệch thời gian cho hiệu ứng viền (như `phase` ngẫu nhiên của OutlineHighlighter).
var phase := 0.0

## Thanh HP/mana/stamina. HP/mana lấy từ UnitStats (max_health theo tier, starting_mana) — cùng bộ giá trị với trận đấu, stamina tạm giữ 100.
var hp := 67.0
var hp_max := 100.0
var mp := 45.0
var mp_max := 100.0
## Stamina: hiện 1px vàng giữa HP và mana (chưa có gameplay tiêu hao -> đầy).
var stamina := 100.0
var stamina_max := 100.0

## Trang bị đang mặc (tối đa MAX_ITEMS). Item chỉ là dữ liệu; khi vào trận BattleRoster copy sang BattleUnitData rồi mới cộng modifier.
const MAX_ITEMS := 3
var items: Array[ItemInstance] = []

## Vùng bấm chuột của unit (giống UnitField.PICK_SIZE/PICK_OFFSET): AABB của CapsuleShape2D cũ (radius 5.5, height 18, scale 2) -> 22x36, tâm (0, -18).
## Dùng chung cho kéo unit, hover và thả item để mọi thứ khớp nhau.
const PICK_SIZE := Vector2(22, 36)
const PICK_OFFSET := Vector2(0, -18)

## Thực thể thật (unit.tscn). Giai đoạn hiện tại luôn null — dành cho trận đấu.
## Khi gán node sau khi record đã nằm trong lưới, báo lưới theo dõi `tree_exited` để ô tự trống nếu node bị xoá trực tiếp.
var unit: Unit : set = _set_unit

## Chỉ số instance trong lưới mesh của UnitField (field cập nhật mỗi lần vẽ lại). Dùng để chỉ ghi lại một instance khi hover / khi frame animation đổi.
var slot := -1

## --- Trượt (snap / đổi chỗ / trả về chỗ cũ) ---
var _slide_from := Vector2.ZERO
var _slide_to := Vector2.ZERO
var _slide_t := 0.0
var _slide_dur := 0.0
var _slide_arc := 0.0
## true = đang trượt -> UnitField phải tick mỗi frame.
var sliding := false

var _sheet_key := ""


## Tạo record với bản sao stats riêng (gộp lên tier không đổi tier của các con khác/thẻ shop dùng chung resource gốc).
func _init(p_stats: UnitStats = null) -> void:
	# Mỗi record phải có bản sao riêng: tier của một con được nâng khi gộp sẽ không làm đổi tier của các con khác / thẻ shop đang dùng chung resource gốc.
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	if stats != null:
		_grab_sheet_key()
		reset_battle_stats()


## Nạp lại HP/mana từ stats (max_health theo tier, starting_mana). Gọi khi tạo record và sau khi lên tier: ngoài trận chưa bị trừ HP nên luôn đầy.
func reset_battle_stats() -> void:
	if stats == null:
		return
	hp_max = float(stats.get_max_health())
	hp = hp_max
	mp_max = float(stats.max_mana)
	mp = float(stats.starting_mana)


## Gán/gỡ node thật -> nhờ lưới nối lại signal `tree_exited` cho đúng ô hiện tại.
func _set_unit(value: Unit) -> void:
	if unit == value:
		return
	unit = value
	if area != null and is_instance_valid(area) and is_instance_valid(area.grid):
		area.grid.sync_unit_watch(self)


## Đọc khoá sheet từ đường dẫn skin (cache, chỉ đọc một lần).
func _grab_sheet_key() -> void:
	var path := stats.skin_path if stats != null else ""
	if path == "":
		return
	# Load một lần rồi nhớ lại: texture đã nằm trong cache của ResourceLoader, nhưng gọi lại mỗi lần vẽ lại (121 con × mỗi lần) thì tốn vô ích.
	var tex := load(path) as Texture2D
	if tex != null and tex.resource_path != "":
		_sheet_key = tex.resource_path
	else:
		_sheet_key = path


## Khoá "bộ skin": một sheet = một nhóm animation (giống UnitSkin._sheet_key).
func sheet_key() -> String:
	if _sheet_key == "":
		_grab_sheet_key()
	return _sheet_key


## Tỉ lệ HP hiện tại (0..1).
func hp_ratio() -> float:
	return clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)


## Tỉ lệ mana hiện tại (0..1).
func mp_ratio() -> float:
	return clampf(mp / maxf(mp_max, 0.001), 0.0, 1.0)


## Tỉ lệ stamina hiện tại (0..1).
func stamina_ratio() -> float:
	return clampf(stamina / maxf(stamina_max, 0.001), 0.0, 1.0)


## Record còn tham chiếu tới stats hợp lệ không.
func is_valid() -> bool:
	return stats != null


## Bản sao danh sách item (không cho nơi khác sửa mảng gốc).
func get_items() -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	out.append_array(items)
	return out


## Số trang bị đang mặc.
func item_count() -> int:
	return items.size()


## Còn mặc thêm được trang bị không (chưa đủ MAX_ITEMS).
func can_equip_item() -> bool:
	return items.size() < MAX_ITEMS


## Gán một item vào ô cuối. Trả false khi đã đủ 3.
func equip_item(stack: ItemInstance) -> bool:
	if stack == null or not can_equip_item():
		return false
	items.append(stack)
	return true


## Tháo trang bị ở một vị trí; null nếu vị trí không hợp lệ.
func remove_item_at(index: int) -> ItemInstance:
	if index < 0 or index >= items.size():
		return null
	return items.pop_at(index)


## Tìm item component đang mặc để ghép (ItemShopUI dùng ItemDB để xác nhận recipe).
func find_item_index(item: Item) -> int:
	if item == null:
		return -1
	for i in items.size():
		var stack := items[i]
		if stack != null and stack.item != null and stack.item.id == item.id:
			return i
	return -1


## Vùng nhận chuột của unit trong thế giới. `grow` = nới rộng thêm hai bên (pixel) để thả item dễ trúng hơn (đầu/chân/icon).
func pick_rect(grow := 0.0) -> Rect2:
	return pick_rect_at(pos, grow)


## Như pick_rect nhưng cho một vị trí bất kỳ (ví dụ BattleUnitData.pos trong trận).
static func pick_rect_at(anchor: Vector2, grow := 0.0) -> Rect2:
	var size := PICK_SIZE + Vector2.ONE * grow * 2.0
	var center := anchor + PICK_OFFSET
	return Rect2(center - size * 0.5, size)


## Khoảng cách từ một điểm thế giới tới vùng nhận chuột (0 = nằm trong vùng).
func distance_to_pick(global_pos: Vector2) -> float:
	return pick_distance(pos, global_pos)


## Khoảng cách từ một điểm tới vùng nhận chuột đặt tại `anchor` (0 = trong vùng).
static func pick_distance(anchor: Vector2, global_pos: Vector2) -> float:
	var rect := pick_rect_at(anchor)
	var delta := (global_pos - rect.get_center()).abs() - rect.size * 0.5
	return Vector2(maxf(delta.x, 0.0), maxf(delta.y, 0.0)).length()


## Trượt tới `target` trong `duration` giây, nhấc lên `arc` px giữa đường. duration <= 0 = đặt ngay.
func slide_to(target: Vector2, duration: float, arc: float) -> void:
	if duration <= 0.0:
		sliding = false
		pos = target
		return
	_slide_from = pos
	_slide_to = target
	_slide_arc = arc
	_slide_dur = maxf(duration, 0.0001)
	_slide_t = 0.0
	sliding = true


## UnitField gọi mỗi frame cho các record đang trượt. Trả về true nếu `pos` đổi.
func tick_slide(delta: float) -> bool:
	if not sliding:
		return false
	_slide_t += delta
	var t := clampf(_slide_t / _slide_dur, 0.0, 1.0)
	var p := _slide_from.lerp(_slide_to, t)
	# Cung parabol: cao nhất ở giữa đường -> cảm giác nhấc lên rồi rơi xuống.
	p.y -= _slide_arc * 4.0 * t * (1.0 - t)
	pos = p
	if t >= 1.0:
		sliding = false
	return true
