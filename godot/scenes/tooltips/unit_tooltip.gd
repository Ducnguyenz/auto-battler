class_name UnitTooltip
extends VBoxContainer
## Bảng thông tin chi tiết một unit phong cách DTCL (TFT Inspect Panel) — cỡ chữ lớn, rõ ràng.
## Gồm: chân dung + viền theo cấp sao, tên + sao + hệ + giá + nút đóng [X], thanh HP (kèm Shield) và mana,
## bảng chỉ số cơ bản (ATK, AP, Armor, MR, Attack Speed, Range) chia 2 dòng, 3 ô trang bị tương tác (hover xem tooltip chi tiết ở bên phải),
## và khung kỹ năng với icon, tên, mana cùng mô tả sát thương động.
## Cập nhật real-time: tự đồng bộ khi trang bị/tháo đồ và khi đánh nhau trong trận.

const BAR_WIDTH := 260.0
const BAR_HEIGHT := 16.0
const MANA_BAR_HEIGHT := 14.0
const ITEM_SLOTS := 3

const FONT := preload("res://assets/fonts/VT323-Regular.ttf")
const COIN := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")

const NAME_COLOR := Color(1.0, 0.88, 0.40)
const TRAIT_COLOR := Color(0.65, 0.82, 0.98)
const SHIELD_COLOR := Color(0.55, 0.86, 1.0)
const HP_COLOR := Color(0.0, 0.733, 0.314)
const MANA_COLOR := Color(0.0, 0.655, 0.937)
const STAT_COLOR := Color(0.88, 0.90, 0.96)


## Thanh độ đầy pixel: nền + viền + phần đã đầy. Tỉ lệ 0..1.
class TooltipBar:
	extends Control

	const BG := Color(0.08, 0.06, 0.05, 1.0)
	const BORDER := Color(0.28, 0.20, 0.12, 1.0)

	var ratio := 1.0
	var fill_color := Color.WHITE

## Khởi tạo thanh (không nhận chuột).
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

## Vẽ nền, phần đã đầy và viền của thanh.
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


var source: Object = null
var stats: UnitStats
var hp := 0.0
var hp_max := 1.0
var mp := 0.0
var mp_max := 1.0
var shield := 0.0
var items: Array[ItemInstance] = []

var atk := 0.0
var ap := 0.0
var armor := 0.0
var mr := 0.0
var atk_speed := 1.0
var atk_range := 1
var is_dead := false

# Cache kiểm tra thay đổi real-time
var _last_hp := -999.0
var _last_hp_max := -999.0
var _last_mp := -999.0
var _last_mp_max := -999.0
var _last_shield := -999.0
var _last_tier := -1
var _last_atk := -999.0
var _last_ap := -999.0
var _last_armor := -999.0
var _last_mr := -999.0
var _last_speed := -999.0
var _last_range := -1
var _last_dead := false
var _last_item_keys: Array[int] = []

var _built := false

# Các node UI
var _portrait_box: PanelContainer
var _portrait_rect: TextureRect
var _name: Label
var _tier_label: Label
var _traits: Label
var _cost_label: Label
var _cost_icon: TextureRect
var _close_btn: Button

var _hp_bar: TooltipBar
var _hp_label: Label
var _mp_bar: TooltipBar
var _mp_label: Label

var _stats_line1: Label
var _stats_line2: Label

var _item_row: HBoxContainer

var _ability_panel: PanelContainer
var _ability_icon: TextureRect
var _ability_name: Label
var _ability_mana: Label
var _ability_desc: RichTextLabel


## Dựng giao diện và áp dữ liệu ban đầu.
func _ready() -> void:
	_build()
	_refresh()


## Đang hiện thì đồng bộ dữ liệu từ source và làm mới khi thay đổi.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if source == null or not is_instance_valid(source):
		return
	_sync_from_source()


## Nhận nguồn là UnitRec hoặc BattleUnitData rồi đọc dữ liệu và dựng bảng.
func setup_from_source(p_source: Object) -> void:
	source = p_source
	_read_source_data()
	_build()
	_refresh()


## Nhận dữ liệu trực tiếp (stats + HP/mana + item) rồi dựng bảng.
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
	if stats != null:
		atk = float(stats._value_for_tier(stats.attack_damage))
		ap = float(stats.ability_power)
		armor = float(stats.armor)
		mr = float(stats.magic_resist)
		atk_speed = stats.attack_speed
		atk_range = stats.attack_range
	_build()
	_refresh()


## Đọc toàn bộ dữ liệu hiển thị từ source (ngoài trận hoặc trong trận).
func _read_source_data() -> void:
	if source is UnitRec:
		var rec := source as UnitRec
		stats = rec.stats
		hp = rec.hp
		hp_max = maxf(rec.hp_max, 1.0)
		mp = rec.mp
		mp_max = maxf(rec.mp_max, 1.0)
		shield = 0.0
		items = []
		items.append_array(rec.items)
		is_dead = false

		if stats != null:
			atk = float(stats._value_for_tier(stats.attack_damage))
			ap = float(stats.ability_power)
			armor = float(stats.armor)
			mr = float(stats.magic_resist)
			var spd_mult := 1.0
			atk_range = stats.attack_range

			# Cộng modifier từ các item đang mặc ngoài trận
			for stack: ItemInstance in items:
				if stack == null or stack.item == null:
					continue
				shield += stack.item.shield_health
				for mod: StatModifier in stack.item.modifiers:
					if mod == null:
						continue
					match mod.type:
						Modifier.Type.UNIT_AD:
							atk += mod.value.flat_value
						Modifier.Type.UNIT_AP:
							ap += mod.value.flat_value
						Modifier.Type.UNIT_ARMOR:
							armor += mod.value.flat_value
						Modifier.Type.UNIT_MAGICRESIST:
							mr += mod.value.flat_value
						Modifier.Type.UNIT_ATTACK_SPEED:
							# percent_value là phân số (0.12 = +12%), không chia 100.
							spd_mult *= (1.0 + mod.value.percent_value)
			atk_speed = stats.attack_speed * spd_mult

	elif source is BattleUnitData:
		var data := source as BattleUnitData
		stats = data.stats
		hp = data.hp
		hp_max = maxf(data.hp_max, 1.0)
		mp = data.mp
		mp_max = maxf(float(stats.max_mana), 1.0) if stats != null else 1.0
		shield = data.shield
		items = []
		items.append_array(data.items)
		is_dead = data.is_dead()

		if stats != null:
			atk = data.modifiers.get_modified_value(
				float(stats._value_for_tier(stats.attack_damage)), Modifier.Type.UNIT_AD)
			ap = data.modifiers.get_modified_value(
				float(stats.ability_power), Modifier.Type.UNIT_AP)
			armor = data.modifiers.get_modified_value(
				float(stats.armor), Modifier.Type.UNIT_ARMOR)
			mr = data.modifiers.get_modified_value(
				float(stats.magic_resist), Modifier.Type.UNIT_MAGICRESIST)
			# get_modified_value(1.0) = 1 + tổng percent -> hệ số tốc độ đánh,
			# dùng cùng công thức với BattleSim.attack_interval_of().
			var spd_mult := data.modifiers.get_modified_value(
				1.0, Modifier.Type.UNIT_ATTACK_SPEED)
			atk_speed = stats.attack_speed * spd_mult
			atk_range = stats.attack_range


## Đồng bộ real-time nếu có dữ liệu thay đổi.
func _sync_from_source() -> void:
	_read_source_data()
	var item_keys: Array[int] = []
	for st: ItemInstance in items:
		if st != null and st.item != null:
			item_keys.append(st.uid)
		else:
			item_keys.append(-1)

	var changed := false
	if not is_equal_approx(hp, _last_hp) or not is_equal_approx(hp_max, _last_hp_max):
		changed = true
	elif not is_equal_approx(mp, _last_mp) or not is_equal_approx(mp_max, _last_mp_max):
		changed = true
	elif not is_equal_approx(shield, _last_shield):
		changed = true
	elif is_dead != _last_dead:
		changed = true
	elif stats != null and stats.tier != _last_tier:
		changed = true
	elif not is_equal_approx(atk, _last_atk) or not is_equal_approx(ap, _last_ap):
		changed = true
	elif not is_equal_approx(armor, _last_armor) or not is_equal_approx(mr, _last_mr):
		changed = true
	elif not is_equal_approx(atk_speed, _last_speed) or atk_range != _last_range:
		changed = true
	elif item_keys != _last_item_keys:
		changed = true

	if changed:
		_refresh()


## Dựng toàn bộ giao diện bảng một lần duy nhất.
func _build() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(BAR_WIDTH, 0)
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_PASS

	# --- 1) Hàng trên: chân dung | cột thông tin | nút đóng [X] ---
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(top_row)

	# Hộp chân dung (36 × 36)
	_portrait_box = PanelContainer.new()
	_portrait_box.custom_minimum_size = Vector2(36, 36)
	var portrait_box_style := StyleBoxFlat.new()
	portrait_box_style.bg_color = Color(0.06, 0.08, 0.12, 1.0)
	portrait_box_style.border_color = Color(0.38, 0.30, 0.16, 1.0)
	portrait_box_style.set_border_width_all(1)
	_portrait_box.add_theme_stylebox_override("panel", portrait_box_style)
	top_row.add_child(_portrait_box)

	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(32, 32)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_box.add_child(_portrait_rect)

	# Cột thông tin
	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 1)
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(info_col)

	# Dòng 1: tên + sao cấp
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", 6)
	info_col.add_child(name_row)

	_name = Label.new()
	_name.add_theme_font_override("font", FONT)
	_name.add_theme_font_size_override("font_size", 24)
	_name.add_theme_color_override("font_color", NAME_COLOR)
	_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("shadow_offset_x", 1)
	_name.add_theme_constant_override("shadow_offset_y", 1)
	name_row.add_child(_name)

	_tier_label = Label.new()
	_tier_label.add_theme_font_override("font", FONT)
	_tier_label.add_theme_font_size_override("font_size", 20)
	_tier_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
	name_row.add_child(_tier_label)

	# Dòng 2: hệ + giá
	var sub_row := HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_theme_constant_override("separation", 6)
	info_col.add_child(sub_row)

	_traits = _make_label(18, TRAIT_COLOR)
	sub_row.add_child(_traits)

	var cost_spacer := Control.new()
	cost_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_row.add_child(cost_spacer)

	_cost_label = _make_label(18, Color(0.92, 0.94, 0.98))
	sub_row.add_child(_cost_label)

	_cost_icon = TextureRect.new()
	_cost_icon.custom_minimum_size = Vector2(14, 14)
	_cost_icon.texture = COIN
	_cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cost_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sub_row.add_child(_cost_icon)

	# Nút đóng [X]
	_close_btn = Button.new()
	_close_btn.text = "x"
	_close_btn.custom_minimum_size = Vector2(20, 20)
	_close_btn.add_theme_font_override("font", FONT)
	_close_btn.add_theme_font_size_override("font_size", 18)
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(_on_close_pressed)
	top_row.add_child(_close_btn)

	# --- 2) Thanh HP/lá chắn & mana ---
	var hp_holder := _make_bar_holder(BAR_HEIGHT, 16)
	add_child(hp_holder)
	_hp_bar = hp_holder.get_child(0) as TooltipBar
	_hp_label = hp_holder.get_child(1) as Label
	_hp_bar.fill_color = HP_COLOR

	var mp_holder := _make_bar_holder(MANA_BAR_HEIGHT, 15)
	add_child(mp_holder)
	_mp_bar = mp_holder.get_child(0) as TooltipBar
	_mp_label = mp_holder.get_child(1) as Label
	_mp_bar.fill_color = MANA_COLOR

	# --- 3) Bảng chỉ số cốt lõi (2 dòng × 3 cột, cỡ 16) ---
	var stats_box := PanelContainer.new()
	var stats_box_style := StyleBoxFlat.new()
	stats_box_style.bg_color = Color(0.08, 0.10, 0.14, 0.85)
	stats_box_style.border_color = Color(0.22, 0.26, 0.34, 1.0)
	stats_box_style.set_border_width_all(1)
	stats_box_style.set_content_margin_all(3)
	stats_box.add_theme_stylebox_override("panel", stats_box_style)
	add_child(stats_box)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 1)
	stats_box.add_child(stats_vbox)

	_stats_line1 = _make_label(16, STAT_COLOR)
	_stats_line1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_vbox.add_child(_stats_line1)

	_stats_line2 = _make_label(16, STAT_COLOR)
	_stats_line2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_vbox.add_child(_stats_line2)

	# --- 4) Hàng trang bị (nhãn cỡ 18, ô 26x26) ---
	var item_bar := HBoxContainer.new()
	item_bar.add_theme_constant_override("separation", 8)
	item_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(item_bar)

	var item_title := _make_label(18, Color(1.0, 0.84, 0.32))
	item_title.text = "TRANG BỊ:"
	item_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item_bar.add_child(item_title)

	_item_row = HBoxContainer.new()
	_item_row.add_theme_constant_override("separation", 5)
	_item_row.mouse_filter = Control.MOUSE_FILTER_PASS
	item_bar.add_child(_item_row)
	for i in ITEM_SLOTS:
		var slot := ItemUI.new()
		slot.name = "Item%d" % (i + 1)
		slot.interactive = true
		_item_row.add_child(slot)

	var item_hint := _make_label(14, Color(0.58, 0.64, 0.74))
	item_hint.text = "(di chuột xem)"
	item_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item_bar.add_child(item_hint)

	# --- 5) Khung kỹ năng ---
	_ability_panel = PanelContainer.new()
	var ability_style := StyleBoxFlat.new()
	ability_style.bg_color = Color(0.06, 0.08, 0.12, 0.95)
	ability_style.border_color = Color(0.24, 0.28, 0.36, 1.0)
	ability_style.set_border_width_all(1)
	ability_style.set_content_margin_all(5)
	_ability_panel.add_theme_stylebox_override("panel", ability_style)
	add_child(_ability_panel)

	var ability_vbox := VBoxContainer.new()
	ability_vbox.add_theme_constant_override("separation", 3)
	ability_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_panel.add_child(ability_vbox)

	var ability_header := HBoxContainer.new()
	ability_header.add_theme_constant_override("separation", 6)
	ability_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_vbox.add_child(ability_header)

	_ability_icon = TextureRect.new()
	_ability_icon.custom_minimum_size = Vector2(20, 20)
	_ability_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ability_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ability_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ability_header.add_child(_ability_icon)

	_ability_name = Label.new()
	_ability_name.add_theme_font_override("font", FONT)
	_ability_name.add_theme_font_size_override("font_size", 20)
	_ability_name.add_theme_color_override("font_color", Color.WHITE)
	ability_header.add_child(_ability_name)

	var ability_spacer := Control.new()
	ability_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability_header.add_child(ability_spacer)

	_ability_mana = Label.new()
	_ability_mana.add_theme_font_override("font", FONT)
	_ability_mana.add_theme_font_size_override("font_size", 16)
	_ability_mana.add_theme_color_override("font_color", MANA_COLOR)
	ability_header.add_child(_ability_mana)

	_ability_desc = RichTextLabel.new()
	_ability_desc.bbcode_enabled = true
	_ability_desc.fit_content = true
	_ability_desc.scroll_active = false
	_ability_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ability_desc.custom_minimum_size = Vector2(BAR_WIDTH - 12, 0)
	_ability_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_desc.add_theme_font_override("normal_font", FONT)
	_ability_desc.add_theme_font_size_override("normal_font_size", 16)
	_ability_desc.add_theme_color_override("default_color", Color(0.88, 0.90, 0.96))
	ability_vbox.add_child(_ability_desc)


## Bấm đóng: nhờ TooltipHandler ẩn bảng.
func _on_close_pressed() -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_unit()


## Tạo một Label cấu hình sẵn (font, cỡ, màu, bóng chữ).
func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Tạo một thanh tiến trình có nhãn số nằm giữa.
func _make_bar_holder(bar_height: float, font_size: int) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(BAR_WIDTH, bar_height)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := TooltipBar.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(bar)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(label)
	return holder


## Đổ toàn bộ dữ liệu hiện tại lên các phần tử của bảng.
func _refresh() -> void:
	if not _built:
		return
	if stats == null:
		_name.text = "?"
		return

	# Chân dung: frame 0 từ skin_path
	if stats.skin_path != "":
		var sheet := load(stats.skin_path) as Texture2D
		if sheet != null:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(0, 0, UnitSkin.FRAME_W, UnitSkin.FRAME_H)
			_portrait_rect.texture = atlas
			_portrait_rect.visible = true
		else:
			_portrait_rect.visible = false
	else:
		_portrait_rect.visible = false

	var p_style := _portrait_box.get_theme_stylebox("panel") as StyleBoxFlat
	if p_style != null:
		p_style.border_color = _tier_color(stats.tier)

	_name.text = stats.name

	var stars := ""
	for s in stats.tier:
		stars += "*"
	_tier_label.text = stars
	_tier_label.add_theme_color_override("font_color", _tier_color(stats.tier))

	var trait_names := Trait.get_trait_names_for_unit(stats)
	_traits.text = " • ".join(trait_names) if not trait_names.is_empty() else ""
	_traits.visible = not trait_names.is_empty()

	_cost_label.text = "%d" % stats.gold_cost

	# Thanh & trạng thái chết
	if is_dead:
		_hp_bar.ratio = 0.0
		_hp_label.text = "ĐÃ CHẾT"
		_mp_bar.ratio = 0.0
		_mp_label.text = "0 / %d" % roundi(mp_max)
	else:
		_hp_bar.ratio = hp / hp_max
		if shield > 0.0:
			_hp_label.text = "%d / %d (+%d)" % [roundi(hp), roundi(hp_max), roundi(shield)]
		else:
			_hp_label.text = "%d / %d" % [roundi(hp), roundi(hp_max)]

		_mp_bar.ratio = mp / mp_max
		_mp_label.text = "%d / %d" % [roundi(mp), roundi(mp_max)]

	# Chỉ số (2 dòng căn giữa, cỡ 16 — tập trung bộ chỉ số cốt lõi)
	_stats_line1.text = "ATK: %d        AP: %d" % [roundi(atk), roundi(ap)]
	_stats_line2.text = "SPD: %.2f/s     RNG: %d" % [atk_speed, atk_range]

	# Trang bị
	for i in ITEM_SLOTS:
		var slot := _item_row.get_child(i) as ItemUI
		slot.item = items[i].item if i < items.size() and items[i] != null else null

	# Kỹ năng
	if stats.ability != null:
		_ability_panel.visible = true
		_ability_icon.texture = stats.ability.texture
		_ability_icon.visible = stats.ability.texture != null
		_ability_name.text = stats.ability.name
		_ability_mana.text = "%d Mana" % stats.max_mana
		_ability_desc.text = get_ability_desc(stats.ability, stats, atk, ap)
	else:
		_ability_panel.visible = true
		_ability_icon.visible = false
		_ability_name.text = "Đánh Thường"
		_ability_mana.text = ""
		_ability_desc.text = "Gây sát thương vật lý bằng đòn đánh thường."

	# Ghi nhớ trạng thái cache
	_last_hp = hp
	_last_hp_max = hp_max
	_last_mp = mp
	_last_mp_max = mp_max
	_last_shield = shield
	_last_tier = stats.tier
	_last_atk = atk
	_last_ap = ap
	_last_armor = armor
	_last_mr = mr
	_last_speed = atk_speed
	_last_range = atk_range
	_last_dead = is_dead
	_last_item_keys.clear()
	for st: ItemInstance in items:
		if st != null and st.item != null:
			_last_item_keys.append(st.uid)
		else:
			_last_item_keys.append(-1)


## Màu viền theo cấp sao.
func _tier_color(tier: int) -> Color:
	var colors := UnitField.TIER_BORDER_COLORS
	return colors[clampi(tier - 1, 0, colors.size() - 1)]


## Mô tả kỹ năng với sát thương đã tính theo AD/AP hiện tại (thay {dmg}/{shield}); không có mô tả sẵn thì sinh theo kiểu kỹ năng.
static func get_ability_desc(ability: BattleAbility, p_stats: UnitStats, p_ad: float = -1.0, p_ap: float = -1.0) -> String:
	if ability == null:
		return "Chỉ đánh thường."
	if p_ad < 0.0 and p_stats != null:
		p_ad = float(p_stats._value_for_tier(p_stats.attack_damage))
	if p_ap < 0.0 and p_stats != null:
		p_ap = float(p_stats.ability_power)
	var dmg := roundi(ability.damage_for_power(p_stats, p_ad, p_ap))
	var shld := roundi(ability.shield_for_power(p_stats, p_ap)) if ability.self_shield > 0.0 else 0

	if not ability.description.is_empty():
		return ability.description.replace("{dmg}", str(dmg)).replace("{shield}", str(shld))

	match ability.style:
		BattleAbility.Style.CLEAVE:
			var desc := "Quét %d ô phía trước, gây [color=#f5c542]%d sát thương[/color] (%d%% AD+AP) và hất lùi 1 ô." % [
				ability.cleave_tiles, dmg, roundi(ability.damage_ratio * 100)
			]
			if shld > 0:
				desc += " Nhận [color=#7fe9ff]%d lá chắn[/color]." % shld
			return desc
		BattleAbility.Style.PIERCING_ARROW:
			return "Bắn mũi tên xuyên gây [color=#f5c542]%d sát thương[/color] (%d%% AD+AP) cho mọi địch trong đường thẳng %d ô." % [
				dmg, roundi(ability.damage_ratio * 100), ability.range_tiles
			]
		BattleAbility.Style.ORB_VOLLEY:
			return "Bắn %d cầu phép. Mỗi cầu gây [color=#6eb4f8]%d sát thương phép[/color] (%d%% AD+AP)." % [
				ability.orb_count, dmg, roundi(ability.damage_ratio * 100)
			]
		BattleAbility.Style.AREA_BURST:
			var desc := "Phát nổ trong %.1f ô gây [color=#f5c542]%d sát thương[/color] (%d%% AD+AP)." % [
				ability.burst_radius_tiles, dmg, roundi(ability.damage_ratio * 100)
			]
			if shld > 0:
				desc += " Nhận [color=#7fe9ff]%d lá chắn[/color]." % shld
			return desc
		BattleAbility.Style.SPREAD_SHOT:
			return "Bắn loạt %d đạn hình quạt, mỗi đạn gây [color=#f5c542]%d sát thương[/color] (%d%% AD)." % [
				ability.projectile_count, dmg, roundi(ability.damage_ratio * 100)
			]
		_:
			return "Gây [color=#f5c542]%d sát thương[/color] lên mục tiêu." % dmg


## Debug cho test: một dòng tóm tắt dữ liệu đang hiện.
func debug_text() -> String:
	var item_count := 0
	for stack: ItemInstance in items:
		if stack != null and stack.item != null:
			item_count += 1
	return "%s T%d %d/%d %d/%d items=%d" % [
		stats.name if stats != null else "?",
		stats.tier if stats != null else 0,
		roundi(hp), roundi(hp_max), roundi(mp), roundi(mp_max), item_count]
