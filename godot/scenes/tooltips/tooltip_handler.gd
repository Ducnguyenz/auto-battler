extends CanvasLayer
## Autoload TooltipHandler — bản data-only.
## Dự án không có node cho unit nên tách thành: TooltipHandler (file này, 3 cửa sổ dùng lại + API show/hide) và unit_tooltip_trigger.gd (hỏi mỗi frame unit/item nào đang dưới chuột rồi gọi API).
## 3 cửa sổ: popup (tooltip unit), popup_2 (tooltip chi tiết item/trait), notice (thông báo ngắn show_timed_popup, tự ẩn sau `time` giây).
## Tách `notice` khỏi `popup` để thông báo không bị trigger hover đóng mất.

const FONT := preload("res://assets/fonts/VT323-Regular.ttf")
const GAME_POPUP := preload("res://scenes/tooltips/game_popup.gd")
const DETAILED_TOOLTIP := preload("res://scenes/tooltips/detailed_tooltip.gd")
const UNIT_TOOLTIP := preload("res://scenes/tooltips/unit_tooltip.gd")

var popup: GamePopup
var popup_2: GamePopup
var notice: GamePopup
var timer: Timer

var _notice_active := false
## Node đang hiện popup_2 (xem show_hover_item/hide_hover_item).
var _hover_owner: Object = null


## Tạo ba cửa sổ dùng lại và timer tự ẩn thông báo.
func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	popup = _make_popup("Popup")
	popup_2 = _make_popup("Popup2")
	notice = _make_popup("Notice")
	timer = Timer.new()
	timer.name = "Timer"
	timer.one_shot = true
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)


## Tạo một cửa sổ popup đặt tên sẵn.
func _make_popup(node_name: String) -> GamePopup:
	var window := GAME_POPUP.new() as GamePopup
	window.name = node_name
	add_child(window)
	return window


# ---------------------------------------------------------------------------
# Tooltip tướng
# ---------------------------------------------------------------------------
const FIXED_UNIT_POS := Vector2(228, 48)
const FIXED_UNIT_POS_RIGHT := Vector2(530, 48)

## Hiện tooltip unit ở vị trí thông minh (kiểu TFT, không che unit đang xem) hoặc `at`. `source` = UnitRec (ngoài trận) hoặc BattleUnitData (trong trận).
func show_unit(source: Object, at: Vector2 = Vector2.ZERO) -> void:
	if source == null:
		return
	if at == Vector2.ZERO or at == FIXED_UNIT_POS:
		at = get_optimal_unit_pos(source)
	if popup.visible and popup.content_container.get_child_count() > 0:
		var existing := popup.content_container.get_child(0) as UnitTooltip
		if existing != null and existing.source == source:
			return
	var tooltip := UNIT_TOOLTIP.new() as UnitTooltip
	if tooltip.has_method("setup_from_source"):
		tooltip.setup_from_source(source)
	elif source is UnitRec:
		var rec := source as UnitRec
		tooltip.setup(rec.stats, rec.hp, rec.hp_max, rec.mp, rec.mp_max,
			rec.items)
	elif source is BattleUnitData:
		var data := source as BattleUnitData
		tooltip.setup(data.stats, data.hp, data.hp_max, data.mp, data.mp_max,
			data.items, data.shield)
	else:
		return
	_notice_active = false
	timer.stop()
	# block_mouse = true để hover được icon item và bấm nút close bên trong tooltip
	popup.show_popup(tooltip, at, true)


## Tính vị trí thông minh: không che unit đang được xem (kiểu TFT).
## Unit ở nửa trái màn hình (< 540) -> mở bên phải (530, 48); unit ở nửa phải (>= 540) -> mở bên trái (228, 48).
func get_optimal_unit_pos(source: Object) -> Vector2:
	if source != null and "pos" in source:
		var pos_val: Variant = source.get("pos")
		if pos_val is Vector2:
			var world_x: float = (pos_val as Vector2).x
			if world_x < 540.0:
				return FIXED_UNIT_POS_RIGHT
			else:
				return FIXED_UNIT_POS
	return FIXED_UNIT_POS


## Ẩn tooltip unit.
func hide_unit() -> void:
	if popup != null:
		popup.hide_popup()


## Kiểm tra chuột có đang nằm trên popup unit hoặc popup chi tiết không.
func is_mouse_over_tooltip() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var mouse_pos := vp.get_mouse_position()
	if popup != null and popup.visible and popup.get_global_rect().has_point(mouse_pos):
		return true
	if popup_2 != null and popup_2.visible and popup_2.get_global_rect().has_point(mouse_pos):
		return true
	return false


# ---------------------------------------------------------------------------
# Tooltip chi tiết (item / trait)
#
# `owner` = node đang hiện tooltip (ở túi đồ, dòng trait, thẻ shop, trigger…).
# Mỗi tooltip chỉ có 1 owner tại một thời điểm; hide của owner khác bị bỏ qua.
# Nhờ vậy: hover từ unit sang panel trait (hoặc ngược lại) không làm tooltip vừa hiện bị node kia ẩn mất - mỗi bên chỉ tắt cái mình đã bật.
# `owner == null` = lệnh ép buộc (dùng cho hide_all/code cũ).
# ---------------------------------------------------------------------------
## Hiện tooltip chi tiết của một item tại `at`, ghi nhận owner.
func show_hover_item(item: Item, at: Vector2, requester: Object = null) -> void:
	if item == null:
		return
	_hover_owner = requester
	popup_2.show_popup(make_item_tooltip(item), at, false)


## Ẩn tooltip chi tiết nếu đúng owner đang giữ nó.
func hide_hover_item(requester: Object = null) -> void:
	if requester != null and _hover_owner != null and requester != _hover_owner:
		return
	_hover_owner = null
	if popup_2 != null:
		popup_2.hide_popup()


## Hiện tooltip chi tiết của một trait tại `at`, ghi nhận owner.
func show_hover_trait(trait_data: Trait, at: Vector2, requester: Object = null) -> void:
	if trait_data == null:
		return
	_hover_owner = requester
	popup_2.show_popup(make_trait_tooltip(trait_data), at, false)


## Tooltip item: tên + mô tả + từng dòng chỉ số (trắng) + hiệu ứng (vàng).
func make_item_tooltip(item: Item) -> DetailedTooltip:
	var tooltip := DETAILED_TOOLTIP.new() as DetailedTooltip
	var data := DetailedTooltip.DetailedTooltipData.new()
	data.texture = item.icon
	data.title = item.name
	data.description = item.description
	var lines := PackedStringArray()
	for line: String in item.get_stat_lines():
		lines.append("[color=#f2f2e6]%s[/color]" % line)
	for line: String in item.get_effect_lines():
		lines.append("[color=#fafa82]%s[/color]" % line)
	data.details = "\n".join(lines)
	data.min_size_x = 190.0
	tooltip.setup(data)
	return tooltip


## Tooltip trait: tên + mô tả + hiệu ứng từng mốc (2/3, 2/4/6…).
func make_trait_tooltip(trait_data: Trait) -> DetailedTooltip:
	var tooltip := DETAILED_TOOLTIP.new() as DetailedTooltip
	var data := DetailedTooltip.DetailedTooltipData.new()
	data.texture = trait_data.icon
	data.title = trait_data.name
	data.description = trait_data.description
	var lines := PackedStringArray()
	for i in trait_data.unit_requirements.size():
		var req := trait_data.unit_requirements[i]
		var effect := ""
		if i < trait_data.trait_bonuses.size() and trait_data.trait_bonuses[i] != null:
			effect = trait_data.trait_bonuses[i].get_effect_text()
		if effect != "":
			lines.append("[color=#fafa82]%d[/color]: %s" % [req, effect])
		else:
			lines.append("[color=#fafa82]%d[/color]: Kích hoạt hiệu ứng hệ %s" % [req, trait_data.name])
	data.details = "\n".join(lines)
	data.min_size_x = 150.0
	tooltip.setup(data)
	return tooltip



# ---------------------------------------------------------------------------
# Thông báo ngắn
# ---------------------------------------------------------------------------
## Hiện một dòng thông báo giữa màn hình rồi tự ẩn sau `time` giây. Dùng khi không có chỗ xếp unit / túi đồ đầy…
func show_timed_popup(message: String, time := 2.0) -> void:
	hide_hover_item()
	hide_unit()
	var label := Label.new()
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.70))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	_notice_active = true
	await notice.show_popup(label, Vector2.ZERO, false)
	notice.center()
	timer.stop()
	timer.wait_time = maxf(time, 0.1)
	timer.start()


## Hết giờ thông báo thì ẩn notice.
func _on_timer_timeout() -> void:
	if _notice_active:
		_notice_active = false
		notice.hide_popup()


## Ẩn cả tooltip unit + tooltip chi tiết (lệnh ép buộc, bỏ qua owner).
func hide_all() -> void:
	hide_unit()
	hide_hover_item()
