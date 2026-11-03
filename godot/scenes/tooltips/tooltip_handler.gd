extends CanvasLayer
## Autoload TooltipHandler (S02E14) - ban data-only.
##
## Khoa hoc: 1 tooltip handler gan vao tung unit (Area2D.input_event) + bench
## item + trait UI. Du an khong co node cho unit, nen tach thanh:
##   - TooltipHandler (file nay): 3 cua so dung lai + API show/hide
##   - custom_nodes/unit_tooltip_trigger.gd: hoi moi frame unit/item nao dang
##     duoi chuot roi goi API (xem file do).
##
## 3 cua so:
##   popup   - tooltip UNIT (UnitTooltip): ten, tier, HP, mana, item dang mac
##   popup_2 - tooltip CHI TIET (DetailedTooltip): item / trait
##   notice  - thong bao ngan (show_timed_popup), tu an sau `time` giay
##
## Tach `notice` khoi `popup` de thong bao khong bi trigger hover dong mat.

const GAME_POPUP := preload("res://scenes/tooltips/game_popup.gd")
const DETAILED_TOOLTIP := preload("res://scenes/tooltips/detailed_tooltip.gd")
const UNIT_TOOLTIP := preload("res://scenes/tooltips/unit_tooltip.gd")

var popup: GamePopup
var popup_2: GamePopup
var notice: GamePopup
var timer: Timer

var _notice_active := false
## Node dang hien popup_2 (xem show_hover_item / hide_hover_item).
var _hover_owner: Object = null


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


func _make_popup(node_name: String) -> GamePopup:
	var window := GAME_POPUP.new() as GamePopup
	window.name = node_name
	add_child(window)
	return window


# ---------------------------------------------------------------------------
# Tooltip unit
# ---------------------------------------------------------------------------
const FIXED_UNIT_POS := Vector2(228, 48)
const FIXED_UNIT_POS_RIGHT := Vector2(530, 48)

## Hien tooltip unit o vi tri thong minh (TFT style, khong che unit dang xem) hoac `at`.
## `source` = UnitRec (ngoai tran) hoac BattleUnitData (trong tran).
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
	# block_mouse = true de hover duoc icon item va bam nut close ben trong tooltip
	popup.show_popup(tooltip, at, true)


## Tinh toan vi tri thong minh: khong che unit dang duoc xem (TFT style).
## Neu unit o nua trai man hinh (< 540) -> mo ben phai (530, 48).
## Neu unit o nua phai man hinh (>= 540) -> mo ben trai (228, 48).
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


func hide_unit() -> void:
	if popup != null:
		popup.hide_popup()


## Kiem tra chuot co dang nam tren popup unit hoac popup chi tiet khong.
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
# Tooltip chi tiet (item / trait)
#
# `owner` = node dang hien tooltip (o tui do, dong trait, the shop, trigger...).
# Moi tooltip chi co 1 owner tai 1 thoi diem; hide cua owner khac bi bo qua.
# Nho vay: hover tu unit sang panel trait (hoac nguoc lai) khong lam tooltip
# vua hien bi node kia an mat - moi ben chi tat cai minh da bat.
# `owner == null` = lenh ep buoc (dung cho hide_all / code cu).
# ---------------------------------------------------------------------------
func show_hover_item(item: Item, at: Vector2, requester: Object = null) -> void:
	if item == null:
		return
	_hover_owner = requester
	popup_2.show_popup(make_item_tooltip(item), at, false)


func hide_hover_item(requester: Object = null) -> void:
	if requester != null and _hover_owner != null and requester != _hover_owner:
		return
	_hover_owner = null
	if popup_2 != null:
		popup_2.hide_popup()


func show_hover_trait(trait_data: Trait, at: Vector2, requester: Object = null) -> void:
	if trait_data == null:
		return
	_hover_owner = requester
	popup_2.show_popup(make_trait_tooltip(trait_data), at, false)


## Tooltip item: ten + mo ta + tung dong chi so (trang) + hieu ung (vang).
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


## Tooltip trait: ten + mo ta + hieu ung tung moc (2/3, 2/4/6...).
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
			lines.append("[color=#fafa82]%d[/color]: Activates %s trait effect" % [req, trait_data.name])
	data.details = "\n".join(lines)
	data.min_size_x = 150.0
	tooltip.setup(data)
	return tooltip



# ---------------------------------------------------------------------------
# Thong bao ngan
# ---------------------------------------------------------------------------
## Hien 1 dong thong bao giua man hinh roi tu an sau `time` giay. Dung khi
## khong co cho xep unit / tui do day...
func show_timed_popup(message: String, time := 2.0) -> void:
	hide_hover_item()
	hide_unit()
	var label := Label.new()
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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


func _on_timer_timeout() -> void:
	if _notice_active:
		_notice_active = false
		notice.hide_popup()


## An ca tooltip unit + tooltip chi tiet (lenh ep buoc, bo qua owner).
func hide_all() -> void:
	hide_unit()
	hide_hover_item()
