class_name ItemShopUI
extends Control
## UI item kieu SHOP: 3 the item ben trai + tui do 8 o ben duoi.
##
## - Mua item bang vang (PlayerStats.gold). Item mua vao tui (ItemBench).
## - Keo item trong tui len tuong de mac (toi da 3 mon / tuong).
## - Keo 2 component cung cong thuc vao nhau de ghep item moi.
## - Keo item vao vung BAN de ban lay vang.
## - Chuot phai icon tren tuong (ItemField) de thao item.
##
## Toan bo du lieu nam trong ItemBench / UnitRec.items / BattleUnitData.items;
## UI chi ve + goi ham, khong tao node cho tung unit.

const FONT := preload("res://assets/fonts/m5x7.ttf")
const COIN := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")
const FRAME_SHADER := preload("res://shader/pixel_frame.gdshader")
const PIXEL_PANEL := preload("res://components/ui/pixel_panel.gd")
const SLOT_VIEW := preload("res://components/ui/item_slot_view.gd")
const DEFAULT_DB := "res://data/items/item_db.tres"

const OFFER_COUNT := 3
const REROLL_COST := 1
const SLOT_SIZE := 48.0
const SLOT_COLUMNS := 4

@export var player_stats: PlayerStats
@export var item_db: ItemDB
@export var game_state: GameState
## ItemBench la RefCounted nen khong @export duoc; tao trong _ready hoac gan tay.
var item_bench: ItemBench
@export var item_field: ItemField
@export var play_areas: Array[PlayArea] = []
## Vung ban item (SellPlace.SellPlayArea). De trong = khong ban bang keo.
@export var sell_area: PlayArea

var offers: Array[Item] = []

var _offer_buttons: Array[PixelButton] = []
var _slot_views: Array[ItemSlotView] = []
var _ghost: TextureRect
var _drag_stack: ItemInstance
var _drag_from_slot := -1
var _hint_label: Label


func _ready() -> void:
	if item_db == null:
		item_db = load(DEFAULT_DB) as ItemDB
	if item_bench == null:
		item_bench = ItemBench.new()
	if player_stats == null:
		var shop := get_node_or_null("../../Shop") as Shop
		if shop != null:
			player_stats = shop.player_stats
	_build_ui()
	item_bench.changed.connect(_refresh_slots)
	if player_stats != null:
		player_stats.changed.connect(_refresh_offers)
	if item_field != null:
		item_field.item_right_clicked.connect(_on_item_right_clicked)
	roll_offers()
	_refresh_slots()
	set_process(true)


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_make_panel(Rect2(0, 0, 216, 144))
	_make_panel(Rect2(0, 152, 216, 272))
	_add_label("ITEM SHOP", Vector2(8, 3), 20, Color(0.98, 0.98, 0.51))
	_add_label("3 vàng / món", Vector2(8, 24), 12, Color(0.68, 0.68, 0.68))

	for i in OFFER_COUNT:
		var button := PixelButton.new()
		button.name = "Offer%d" % i
		button.position = Vector2(6 + i * 70, 40)
		button.size = Vector2(64, 96)
		button.vertical = true
		button.icon_scale = 3.0
		button.font_size = 13
		button.sub_font_size = 14
		button.sub_icon = COIN
		button.sub_icon_scale = 1.0
		button.pressed.connect(_on_offer_pressed.bind(i))
		add_child(button)
		_offer_buttons.append(button)

	var reroll := PixelButton.new()
	reroll.name = "Reroll"
	reroll.position = Vector2(6, 122)
	reroll.size = Vector2(112, 20)
	reroll.text = "reroll"
	reroll.font_size = 16
	reroll.subtext = str(REROLL_COST)
	reroll.sub_icon = COIN
	reroll.sub_font_size = 16
	reroll.pressed.connect(_on_reroll_pressed)
	add_child(reroll)

	_add_label("TÚI ĐỒ", Vector2(8, 155), 20, Color(0.98, 0.98, 0.51))
	_add_label("Kéo lên tướng để mặc", Vector2(8, 176), 12,
		Color(0.68, 0.68, 0.68))

	for i in item_bench.slots.size():
		var view := SLOT_VIEW.new() as ItemSlotView
		view.name = "Slot%d" % i
		view.position = Vector2(8 + (i % SLOT_COLUMNS) * 52,
			196 + (i / SLOT_COLUMNS) * 52)
		view.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		view.slot_index = i
		view.shop_ui = self
		add_child(view)
		_slot_views.append(view)

	_hint_label = _add_label("", Vector2(8, 304), 12, Color(0.72, 0.72, 0.72))
	_hint_label.size = Vector2(200, 80)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.text = "Tối đa 3 món / tướng.\n2 component đúng công thức tự ghép.\nChuột phải icon trên tướng để tháo."

	_ghost = TextureRect.new()
	_ghost.name = "DragItem"
	_ghost.size = Vector2(32, 32)
	_ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_SCALE
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.z_index = 100
	_ghost.visible = false
	add_child(_ghost)


func _make_panel(rect: Rect2) -> ColorRect:
	var panel := PIXEL_PANEL.new() as ColorRect
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FRAME_SHADER
	mat.set_shader_parameter("frame_px", rect.size)
	mat.set_shader_parameter("pixel", 1.0)
	mat.set_shader_parameter("border", 1.0)
	mat.set_shader_parameter("bg_color", Color(0.07, 0.055, 0.04, 0.94))
	mat.set_shader_parameter("border_color", Color(0.38, 0.25, 0.14, 1.0))
	mat.set_shader_parameter("hover_color", Color(0.98, 0.98, 0.51, 1.0))
	mat.set_shader_parameter("fill", -1.0)
	panel.material = mat
	add_child(panel)
	return panel


func _add_label(text: String, pos: Vector2, font_size: int,
		color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(label)
	return label


# ---------------------------------------------------------------------------
# Shop: roll / mua / doi
# ---------------------------------------------------------------------------
func roll_offers() -> void:
	offers.clear()
	var components := item_db.get_component_items()
	for i in OFFER_COUNT:
		if components.is_empty():
			offers.append(null)
		else:
			offers.append(components[randi_range(0, components.size() - 1)])
	_refresh_offers()


func _on_offer_pressed(index: int) -> void:
	if index < 0 or index >= offers.size():
		return
	var item := offers[index]
	if item == null or player_stats == null:
		return
	if player_stats.gold < item.gold_cost:
		return
	if not item_bench.has_space():
		_flash_hint("Túi đồ đầy!")
		return
	var slot := item_bench.add_item(ItemInstance.new(item))
	if slot < 0:
		_flash_hint("Túi đồ đầy!")
		return
	player_stats.gold -= item.gold_cost
	offers[index] = null
	_play_sfx(AudioCues.BUY)
	_refresh_offers()


func _on_reroll_pressed() -> void:
	if player_stats == null or player_stats.gold < REROLL_COST:
		return
	player_stats.gold -= REROLL_COST
	_play_sfx(AudioCues.REROLL)
	roll_offers()


func _refresh_offers() -> void:
	for i in _offer_buttons.size():
		var button := _offer_buttons[i]
		var item: Item = offers[i] if i < offers.size() else null
		if item == null:
			button.visible = false
			continue
		button.visible = true
		button.text = item.name
		button.icon = item.icon
		button.subtext = str(item.gold_cost)
		button.sub_icon = COIN
		button.tooltip_text = item.get_tooltip()
		button.disabled = player_stats == null \
			or player_stats.gold < item.gold_cost


# ---------------------------------------------------------------------------
# Tui do
# ---------------------------------------------------------------------------
func _refresh_slots() -> void:
	for i in _slot_views.size():
		var stack: ItemInstance = item_bench.slots[i] if i < item_bench.slots.size() else null
		_slot_views[i].set_stack(stack)


func _refresh_hint() -> void:
	if _hint_label != null:
		_hint_label.text = "Tối đa 3 món / tướng.\n2 component đúng công thức tự ghép.\nChuột phải icon trên tướng để tháo."


func _flash_hint(text: String) -> void:
	if _hint_label == null:
		return
	_hint_label.text = text
	_hint_label.modulate = Color(1, 0.55, 0.45)
	get_tree().create_timer(1.4).timeout.connect(func() -> void:
		_hint_label.modulate = Color.WHITE
		_refresh_hint())


# ---------------------------------------------------------------------------
# Keo / tha
# ---------------------------------------------------------------------------
func begin_drag_from_slot(slot_index: int) -> void:
	if _drag_stack != null or _is_battling():
		return
	if slot_index < 0 or slot_index >= item_bench.slots.size():
		return
	var stack := item_bench.take_at(slot_index)
	if stack == null or stack.item == null:
		return
	_drag_stack = stack
	_drag_from_slot = slot_index
	_ghost.texture = stack.item.icon
	_ghost.visible = true
	_update_ghost(get_local_mouse_position())


func _process(_delta: float) -> void:
	if _drag_stack != null:
		_update_ghost(get_local_mouse_position())


func _update_ghost(local_pos: Vector2) -> void:
	_ghost.position = local_pos - _ghost.size * 0.5


func _input(event: InputEvent) -> void:
	if _drag_stack == null:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed:
			_drop_at(get_global_mouse_position())
			get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			_cancel_drag()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel_drag"):
		_cancel_drag()
		get_viewport().set_input_as_handled()


func _cancel_drag() -> void:
	if _drag_stack == null:
		return
	item_bench.put_at(_drag_from_slot, _drag_stack)
	_end_drag()


func _end_drag() -> void:
	_drag_stack = null
	_drag_from_slot = -1
	_ghost.visible = false


func _drop_at(global_pos: Vector2) -> void:
	var stack := _drag_stack
	var from_slot := _drag_from_slot
	if stack == null:
		return

	# 1) Tha vao 1 o khac trong tui: ghep neu co cong thuc, khong thi doi cho.
	var to_slot := _slot_at(global_pos)
	if to_slot >= 0 and to_slot != from_slot:
		var other: ItemInstance = item_bench.slots[to_slot]
		if other != null and other.item != null \
				and stack.item.component and other.item.component:
			var recipe := item_db.find_recipe(stack.item, other.item)
			if recipe != null:
				item_bench.put_at(to_slot, ItemInstance.new(recipe.result))
				_play_sfx(AudioCues.LEVEL_UP)
				_end_drag()
				return
		item_bench.put_at(from_slot, other)
		item_bench.put_at(to_slot, stack)
		_end_drag()
		return

	# 2) Tha len tuong -> mac / ghep tren tuong.
	var rec := _unit_at(global_pos)
	if rec != null:
		if _try_equip(rec, stack):
			_end_drag()
			return
		_flash_hint("Tướng đã đủ 3 món!")
		item_bench.put_at(from_slot, stack)
		_end_drag()
		return

	# 3) Tha vao vung ban -> ban item.
	if _over_sell(global_pos):
		if player_stats != null and stack.item != null:
			player_stats.gold += maxi(stack.item.sell_value, 1)
		_play_sfx(AudioCues.BUY)
		_end_drag()
		return

	# 4) Tha ra ngoai -> tra ve o cu.
	item_bench.put_at(from_slot, stack)
	_end_drag()


## Mac item vao 1 UnitRec. Tra true khi da mac / ghep thanh cong.
func _try_equip(rec: UnitRec, stack: ItemInstance) -> bool:
	if rec == null or stack == null or stack.item == null or _is_battling():
		return false
	var recipe := item_db.get_recipe_for_new_item(rec.items, stack.item)
	if recipe != null:
		var other := recipe.get_other_source_item(stack.item)
		var index := db_find(rec.items, other)
		if index >= 0:
			rec.items[index] = ItemInstance.new(recipe.result)
			_play_sfx(AudioCues.LEVEL_UP)
			return true
	if rec.equip_item(stack):
		_play_sfx(AudioCues.UNIT_PLACE)
		return true
	return false


## Public cho test: mac item theo id vao rec (khong qua keo chuot).
func equip_item_by_id(rec: UnitRec, item_id: StringName) -> bool:
	var stack := item_db.make_instance(item_id)
	return _try_equip(rec, stack)


func db_find(equipped: Array[ItemInstance], item: Item) -> int:
	for i in equipped.size():
		var stack := equipped[i]
		if stack != null and stack.item != null and item != null \
				and stack.item.id == item.id:
			return i
	return -1


func _slot_at(global_pos: Vector2) -> int:
	for i in _slot_views.size():
		if _slot_views[i].get_global_rect().has_point(global_pos):
			return i
	return -1


func _unit_at(global_pos: Vector2) -> UnitRec:
	for area: PlayArea in play_areas:
		if area == null:
			continue
		var tile := area.get_tile_from_global(global_pos)
		if not area.is_tile_in_bounds(tile):
			continue
		var rec := area.get_unit_at(tile)
		if rec != null:
			return rec
	return null


func _over_sell(global_pos: Vector2) -> bool:
	return sell_area != null and sell_area.is_tile_in_bounds(
		sell_area.get_tile_from_global(global_pos))


func _is_battling() -> bool:
	return game_state != null and game_state.current_phase == GameState.Phase.BATTLE


func _on_item_right_clicked(owner: Object, item_index: int) -> void:
	if _is_battling():
		return
	var rec := owner as UnitRec
	if rec == null:
		return
	var stack := rec.remove_item_at(item_index)
	if stack == null:
		return
	if item_bench.add_item(stack) < 0:
		rec.items.insert(item_index, stack)
		_flash_hint("Túi đồ đầy, không tháo được!")
		return
	_play_sfx(AudioCues.UNIT_PLACE)


func _play_sfx(stream: AudioStream) -> void:
	var player := get_node_or_null("/root/SFXPlayer")
	if player != null and stream != null:
		player.play(stream)
