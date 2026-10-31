class_name UnitTooltip
extends VBoxContainer
## Tooltip 1 unit (S02E14): tier + ten + HP + mana + toi da 3 item dang mac.
##
## Khoa hoc doc truc tiep UnitStats / ItemHandler cua node BattleUnit. Du an
## khong co node cho unit, nen tooltip nhan DU LIEU da chot:
##   - UnitRec (ngoai tran)      : stats + hp/mp hien tai + rec.items
##   - BattleUnitData (trong tran): stats + hp/mp hien tai + data.items
## Nho vay cung 1 tooltip dung cho ca 2 giai doan, khong phu thuoc scene unit.
##
## Thanh HP/mana ve bang `_draw` (1 Control = 1 draw call, pixel 1:1) giong
## thanh bar trong UnitField, khong dung ProgressBar (bo goc / gradient).

const BAR_WIDTH := 210.0
const BAR_HEIGHT := 16.0
const TIER_SIZE := 22.0
const ITEM_SLOTS := 3

const NAME_COLOR := Color(1.0, 0.84, 0.32)
const TRAIT_COLOR := Color(0.62, 0.82, 1.0)
const SHIELD_COLOR := Color(0.55, 0.86, 1.0)
const HP_COLOR := Color(0.0, 0.733, 0.314)
const MANA_COLOR := Color(0.0, 0.655, 0.937)


## Thanh do day pixel: nen + vien + phan da day. Ti le 0..1.
class TooltipBar:
	extends Control

	const BG := Color(0.10, 0.06, 0.05, 1.0)
	const BORDER := Color(0.31, 0.20, 0.12, 1.0)

	var ratio := 1.0
	var fill_color := Color.WHITE

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, BG, true)
		var inner := rect.grow(-1.0)
		var filled := clampf(ratio, 0.0, 1.0)
		if filled > 0.0 and inner.size.x > 0.0:
			var w := floorf(inner.size.x * filled)
			draw_rect(Rect2(inner.position, Vector2(maxf(w, 1.0), inner.size.y)),
				fill_color, true)
		draw_rect(rect, BORDER, false, 1.0)


var stats: UnitStats
var hp := 0.0
var hp_max := 1.0
var mp := 0.0
var mp_max := 1.0
var shield := 0.0
var items: Array[ItemInstance] = []

var _built := false
var _tier_frame: ColorRect
var _tier_label: Label
var _name: Label
var _traits: Label
var _hp_bar: TooltipBar
var _hp_label: Label
var _shield_label: Label
var _mp_bar: TooltipBar
var _mp_label: Label
var _item_row: HBoxContainer


func _ready() -> void:
	_build()
	_refresh()


func setup(p_stats: UnitStats, p_hp: float, p_hp_max: float,
		p_mp: float, p_mp_max: float,
		p_items: Array[ItemInstance] = [], p_shield := 0.0) -> void:
	stats = p_stats
	hp = p_hp
	hp_max = maxf(p_hp_max, 1.0)
	mp = p_mp
	mp_max = maxf(p_mp_max, 1.0)
	shield = p_shield
	items = []
	items.append_array(p_items)
	_build()
	_refresh()


func _build() -> void:
	if _built:
		return
	_built = true
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# --- Hang tieu de: o tier + ten
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 6)
	add_child(title_row)

	_tier_frame = ColorRect.new()
	_tier_frame.custom_minimum_size = Vector2(TIER_SIZE, TIER_SIZE)
	_tier_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(_tier_frame)

	_tier_label = Label.new()
	_tier_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tier_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tier_label.add_theme_font_size_override("font_size", 20)
	_tier_label.add_theme_color_override("font_color", Color(0.05, 0.05, 0.06))
	_tier_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tier_frame.add_child(_tier_label)

	_name = Label.new()
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 24)
	_name.add_theme_color_override("font_color", NAME_COLOR)
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 2)
	_name.clip_text = true
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(_name)

	_traits = _make_label(18, TRAIT_COLOR)
	add_child(_traits)

	# --- HP / shield / mana
	var hp_holder := _make_bar_holder()
	add_child(hp_holder)
	_hp_bar = hp_holder.get_child(0) as TooltipBar
	_hp_label = hp_holder.get_child(1) as Label
	_hp_bar.fill_color = HP_COLOR

	_shield_label = _make_label(18, SHIELD_COLOR)
	add_child(_shield_label)

	var mp_holder := _make_bar_holder()
	add_child(mp_holder)
	_mp_bar = mp_holder.get_child(0) as TooltipBar
	_mp_label = mp_holder.get_child(1) as Label
	_mp_bar.fill_color = MANA_COLOR

	# --- Hang item (luon du 3 o de tooltip khong nhay kich thuoc)
	_item_row = HBoxContainer.new()
	_item_row.add_theme_constant_override("separation", 4)
	_item_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_item_row)
	for i in ITEM_SLOTS:
		var slot := ItemUI.new()
		slot.name = "Item%d" % (i + 1)
		# Tooltip unit la popup hover: icon chi de xem, khong nhan chuot
		# (xem chi tiet item bang cach hover icon tren unit).
		slot.interactive = false
		_item_row.add_child(slot)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Control chua [TooltipBar, Label thong so] chong len nhau.
func _make_bar_holder() -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := TooltipBar.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(bar)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(label)
	return holder


func _refresh() -> void:
	if not _built:
		return
	if stats == null:
		_name.text = "?"
		return
	_tier_frame.color = _tier_color(stats.tier)
	_tier_label.text = str(stats.tier)
	_name.text = stats.name

	var trait_names := Trait.get_trait_names_for_unit(stats)
	_traits.text = " / ".join(trait_names)
	_traits.visible = trait_names.size() > 0

	_hp_bar.ratio = hp / hp_max
	_hp_label.text = "%d / %d" % [roundi(hp), roundi(hp_max)]
	_shield_label.text = "Shield +%d" % roundi(shield)
	_shield_label.visible = shield > 0.0

	_mp_bar.ratio = mp / mp_max
	_mp_label.text = "%d / %d" % [roundi(mp), roundi(mp_max)]

	for i in ITEM_SLOTS:
		var slot := _item_row.get_child(i) as ItemUI
		slot.item = items[i].item if i < items.size() and items[i] != null else null


func _tier_color(tier: int) -> Color:
	var colors := UnitField.TIER_BORDER_COLORS
	return colors[clampi(tier - 1, 0, colors.size() - 1)]


## Debug cho test: 1 dong tom tat du lieu dang hien.
func debug_text() -> String:
	var item_count := 0
	for stack: ItemInstance in items:
		if stack != null and stack.item != null:
			item_count += 1
	return "%s T%d %d/%d %d/%d items=%d" % [
		stats.name if stats != null else "?",
		stats.tier if stats != null else 0,
		roundi(hp), roundi(hp_max), roundi(mp), roundi(mp_max), item_count]
