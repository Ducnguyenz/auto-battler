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
const SLOT_COLUMNS := 3
const SLOT_GAP := 6.0
## Ban kinh (pixel) quanh vung nhan chuot cua unit van duoc tinh la tha trung.
## Du 8px de tha lech / tha len dau van an, nhung khong an sang unit ben canh.
const DROP_ACCEPT_RADIUS := 8.0

@export var player_stats: PlayerStats
@export var item_db: ItemDB
@export var game_state: GameState
## ItemBench la RefCounted nen khong @export duoc; tao trong _ready hoac gan tay.
var item_bench: ItemBench
@export var item_field: ItemField
@export var play_areas: Array[PlayArea] = []
## Vung ban item (SellPlace.SellPlayArea). De trong = khong ban bang keo.
@export var sell_area: PlayArea
## Vung ban SellPlace cua scene (chua vung ban, o badge gia, hieu ung coin burst).
@export var sell_place: SellPlace
## Danh sach item co san trong tui khi khoi tao.
@export var initial_items: Array[Item] = []

var offers: Array[Item] = []

var _offer_buttons: Array[PixelButton] = []
var _slot_views: Array[ItemSlotView] = []
var _ghost: TextureRect
var _drag_stack: ItemInstance
var _drag_from_slot := -1
var _hint_label: Label

var _scroll_container: ScrollContainer
var _slot_content: Control
var _scroll_tween: Tween
## BattleHandler (tu tim). Dung de dong bo item khi unit dang trong tran.
var _battle_handler: BattleHandler
var _last_phase: GameState.Phase = GameState.Phase.PREPARATION


func _ready() -> void:
	if item_db == null:
		item_db = load(DEFAULT_DB) as ItemDB
	if item_bench == null:
		item_bench = ItemBench.new()
	for item_res: Item in initial_items:
		if item_res != null:
			item_bench.add_item(ItemInstance.new(item_res))
	if player_stats == null:
		var shop := get_node_or_null("../../Shop") as Shop
		if shop != null:
			player_stats = shop.player_stats
	_build_ui()
	item_bench.changed.connect(_refresh_slots)
	if player_stats != null:
		player_stats.changed.connect(_refresh_offers)
	if game_state != null:
		_last_phase = game_state.current_phase
		game_state.changed.connect(_on_phase_changed)
	if item_field != null:
		item_field.item_right_clicked.connect(_on_item_right_clicked)
	_connect_combiner()
	_connect_combiner.call_deferred()
	roll_offers()
	_refresh_slots()
	set_process(true)


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_make_panel(Rect2(0, 0, 216, 142))
	_make_panel(Rect2(0, 148, 216, 276))
	_add_label("ITEM SHOP", Vector2(8, 6), 24, Color(1.0, 0.84, 0.32))

	for i in OFFER_COUNT:
		var button := PixelButton.new()
		button.name = "Offer%d" % i
		button.position = Vector2(8 + i * 68, 30)
		button.size = Vector2(64, 70)
		button.vertical = true
		button.icon_scale = 3.0
		button.font_size = 18
		button.sub_font_size = 20
		button.text_color = Color(0.97, 0.93, 0.80)
		button.sub_color = Color(1.0, 0.84, 0.32)
		button.sub_icon = COIN
		button.sub_icon_scale = 2.0
		button.base_color = Color(0.04, 0.06, 0.09, 0.92)
		button.accent = Color(0.20, 0.25, 0.32, 1.0)
		button.pressed.connect(_on_offer_pressed.bind(i))
		button.mouse_entered.connect(_on_offer_hover.bind(i))
		button.mouse_exited.connect(_on_offer_unhover)
		add_child(button)
		_offer_buttons.append(button)

	var reroll := PixelButton.new()
	reroll.name = "Reroll"
	reroll.position = Vector2(8, 106)
	reroll.size = Vector2(200, 28)
	reroll.text = "reroll"
	reroll.font_size = 22
	reroll.subtext = str(REROLL_COST)
	reroll.sub_icon = COIN
	reroll.sub_font_size = 22
	reroll.text_color = Color(0.97, 0.93, 0.80)
	reroll.sub_color = Color(1.0, 0.84, 0.32)
	reroll.base_color = Color(0.04, 0.06, 0.09, 0.92)
	reroll.accent = Color(0.20, 0.25, 0.32, 1.0)
	reroll.pressed.connect(_on_reroll_pressed)
	add_child(reroll)

	_add_label("INVENTORY", Vector2(8, 154), 24, Color(1.0, 0.84, 0.32))

	_scroll_container = ScrollContainer.new()
	_scroll_container.name = "SlotScroll"
	_scroll_container.position = Vector2(24, 184)
	_scroll_container.size = Vector2(168, 210)
	_scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll_container.focus_mode = Control.FOCUS_NONE
	add_child(_scroll_container)

	var vbar := _scroll_container.get_v_scroll_bar()
	var bg_box := StyleBoxFlat.new()
	bg_box.bg_color = Color(0.08, 0.10, 0.14, 0.90)
	bg_box.set_corner_radius_all(2)

	var grabber_box := StyleBoxFlat.new()
	grabber_box.bg_color = Color(0.35, 0.40, 0.50, 1.0)
	grabber_box.set_corner_radius_all(2)

	var grabber_hover := StyleBoxFlat.new()
	grabber_hover.bg_color = Color(1.0, 0.84, 0.32, 1.0)
	grabber_hover.set_corner_radius_all(2)

	vbar.add_theme_stylebox_override("scroll", bg_box)
	vbar.add_theme_stylebox_override("grabber", grabber_box)
	vbar.add_theme_stylebox_override("grabber_highlight", grabber_hover)
	vbar.add_theme_stylebox_override("grabber_pressed", grabber_hover)
	vbar.custom_minimum_size.x = 6.0

	_slot_content = Control.new()
	_slot_content.name = "SlotContent"
	_slot_content.mouse_filter = Control.MOUSE_FILTER_PASS
	var total_rows := int(ceil(float(item_bench.slots.size()) / float(SLOT_COLUMNS)))
	var content_h := 0
	if total_rows > 0:
		content_h = (total_rows - 1) * int(SLOT_SIZE + SLOT_GAP) + int(SLOT_SIZE)
	_slot_content.custom_minimum_size = Vector2(168, content_h)
	_scroll_container.add_child(_slot_content)

	for i in item_bench.slots.size():
		var view := SLOT_VIEW.new() as ItemSlotView
		view.name = "Slot%d" % i
		var col := i % SLOT_COLUMNS
		var row := int(float(i) / float(SLOT_COLUMNS))
		view.position = Vector2(6 + col * (SLOT_SIZE + SLOT_GAP), row * (SLOT_SIZE + SLOT_GAP))
		view.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		view.slot_index = i
		view.shop_ui = self
		_slot_content.add_child(view)
		_slot_views.append(view)

	_hint_label = _add_label("", Vector2(8, 398), 16, Color(1.0, 0.84, 0.32), 200.0, HORIZONTAL_ALIGNMENT_CENTER)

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


func _make_panel(rect: Rect2, bg_col: Color = Color(0.05, 0.07, 0.10, 0.96), border_col: Color = Color(0.20, 0.25, 0.34, 1.0)) -> ColorRect:
	var panel := PIXEL_PANEL.new() as ColorRect
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FRAME_SHADER
	mat.set_shader_parameter("frame_px", rect.size)
	mat.set_shader_parameter("pixel", 1.0)
	mat.set_shader_parameter("border", 1.0)
	mat.set_shader_parameter("bg_color", bg_col)
	mat.set_shader_parameter("border_color", border_col)
	mat.set_shader_parameter("hover_color", Color(0.98, 0.98, 0.51, 1.0))
	mat.set_shader_parameter("fill", -1.0)
	panel.material = mat
	add_child(panel)
	return panel


func _add_label(text: String, pos: Vector2, font_size: int,
		color: Color, width: float = 0.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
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
	if width > 0.0:
		label.size.x = width
		label.horizontal_alignment = align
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
		_flash_hint("Inventory is full!")
		return
	var slot := item_bench.add_item(ItemInstance.new(item))
	if slot < 0:
		_flash_hint("Inventory is full!")
		return
	player_stats.gold -= item.gold_cost
	offers[index] = null
	_play_sfx(AudioCues.BUY)
	_refresh_offers()
	ensure_slot_visible(slot)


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
		button.tooltip_text = ""
		var cant_afford := player_stats == null or player_stats.gold < item.gold_cost
		button.disabled = cant_afford
		button.sub_color = Color(0.92, 0.38, 0.32) if cant_afford else Color(1.0, 0.84, 0.32)


## Ep14: hover the item -> DetailedTooltip (item + chi so) thay tooltip native.
func _on_offer_hover(index: int) -> void:
	if index < 0 or index >= offers.size() or offers[index] == null:
		return
	var button := _offer_buttons[index]
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.show_hover_item(offers[index],
			button.get_global_rect().end + Vector2(6.0, -8.0), self)


func _on_offer_unhover() -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


# ---------------------------------------------------------------------------
# Tui do
# ---------------------------------------------------------------------------
func _refresh_slots() -> void:
	for i in _slot_views.size():
		var stack: ItemInstance = item_bench.slots[i] if i < item_bench.slots.size() else null
		_slot_views[i].set_stack(stack)


func ensure_slot_visible(slot_index: int) -> void:
	if _scroll_container == null:
		return
	var vbar := _scroll_container.get_v_scroll_bar()
	var max_scroll := vbar.max_value - _scroll_container.size.y
	if max_scroll <= 0:
		return
	var target := 0.0
	if slot_index >= SLOT_COLUMNS * 2:
		target = max_scroll
	else:
		target = 0.0

	if _scroll_tween != null and _scroll_tween.is_valid():
		_scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scroll_tween.tween_property(_scroll_container, "scroll_vertical", int(target), 0.2)


## Ban nhanh 1 item o vi tri slot_index (khong can keo chuot). Tra ve true neu ban thanh cong.
func quick_sell_at_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= item_bench.slots.size():
		return false
	var stack := item_bench.take_at(slot_index)
	if stack == null or stack.item == null:
		return false
	var sp := _resolve_sell_place()
	var sold := false
	if sp != null:
		if sp.player_stats == null and player_stats != null:
			sp.player_stats = player_stats
		sold = sp.sell_item(stack, sp.get_global_mouse_position())
	if not sold:
		if player_stats != null:
			player_stats.gold += maxi(stack.item.sell_value, 1)
		_play_sfx(AudioCues.SELL)
	return true


func _refresh_hint() -> void:
	if _hint_label != null:
		_hint_label.text = ""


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
	if _drag_stack != null:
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
	var sp := _resolve_sell_place()
	if sp != null:
		sp.begin_item_drag(stack)


func _process(_delta: float) -> void:
	if _drag_stack != null:
		_update_ghost(get_local_mouse_position())
		var sp := _resolve_sell_place()
		if sp != null:
			sp.update_item_drag(sp.get_global_mouse_position())


func _update_ghost(local_pos: Vector2) -> void:
	_ghost.position = local_pos - _ghost.size * 0.5


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_sell"):
		if _drag_stack != null:
			var stack := _drag_stack
			var sp := _resolve_sell_place()
			var sold := false
			if sp != null:
				if sp.player_stats == null and player_stats != null:
					sp.player_stats = player_stats
				sold = sp.sell_item(stack, sp.get_global_mouse_position())
			if not sold:
				if player_stats != null and stack.item != null:
					player_stats.gold += maxi(stack.item.sell_value, 1)
				_play_sfx(AudioCues.SELL)
			_end_drag()
			get_viewport().set_input_as_handled()
			return
		else:
			var slot := _slot_at(get_global_mouse_position())
			if slot >= 0 and quick_sell_at_slot(slot):
				get_viewport().set_input_as_handled()
				return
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
	var stack := _drag_stack
	var from_slot := _drag_from_slot
	_end_drag()
	_return_stack(stack, from_slot)


## Tra item dang keo ve tui. Uu tien o cu; neu o da bi chiem thi lay o trong
## dau tien de khong lam mat item.
func _return_stack(stack: ItemInstance, preferred: int) -> void:
	if stack == null:
		return
	if preferred >= 0 and preferred < item_bench.slots.size() \
			and item_bench.slots[preferred] == null:
		item_bench.put_at(preferred, stack)
		return
	var slot := item_bench.add_item(stack)
	if slot >= 0:
		return
	# Chi xay ra khi tui day bat thuong; ghi log thay vi mat item.
	push_warning("ItemShopUI: khong con o trong de tra item ve tui.")


## Vao tran / ket thuc tran khi dang keo do: huy keo de khong bi ket ghost.
## Sau khi ket thuc tran (BATTLE -> PREPARATION): tu dong doi 3 the item moi.
func _on_phase_changed() -> void:
	_cancel_drag()
	if game_state == null:
		return
	if game_state.current_phase == _last_phase:
		return
	var old_phase := _last_phase
	_last_phase = game_state.current_phase
	if old_phase == GameState.Phase.BATTLE and game_state.current_phase == GameState.Phase.PREPARATION:
		on_round_start()


## Dau vong moi: tu dong roll 3 component item moi cho cua hang trang bi.
func on_round_start() -> void:
	roll_offers()


func _end_drag() -> void:
	_drag_stack = null
	_drag_from_slot = -1
	_ghost.visible = false
	var sp := _resolve_sell_place()
	if sp != null:
		sp.end_item_drag()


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
		_flash_hint("This unit already has 3 items!")
		_return_stack(stack, from_slot)
		_end_drag()
		return

	# 3) Tha vao vung ban -> ban item.
	if _over_sell(global_pos):
		var sp := _resolve_sell_place()
		var sold := false
		if sp != null:
			if sp.player_stats == null and player_stats != null:
				sp.player_stats = player_stats
			var drop_burst_pos := sp.get_global_mouse_position()
			if not sp.contains(drop_burst_pos, 16.0) and sp.contains(global_pos, 16.0):
				drop_burst_pos = global_pos
			sold = sp.sell_item(stack, drop_burst_pos)
		if not sold:
			if player_stats != null and stack.item != null:
				player_stats.gold += maxi(stack.item.sell_value, 1)
			_play_sfx(AudioCues.SELL)
		_end_drag()
		return

	# 4) Tha ra ngoai -> tra ve o cu.
	_return_stack(stack, from_slot)
	_end_drag()


## Mac item vao 1 UnitRec. Tra true khi da mac / ghep thanh cong.
func _try_equip(rec: UnitRec, stack: ItemInstance) -> bool:
	if rec == null or stack == null or stack.item == null:
		return false
	var recipe := item_db.get_recipe_for_new_item(rec.items, stack.item)
	if recipe != null:
		var other := recipe.get_other_source_item(stack.item)
		var index := db_find(rec.items, other)
		if index >= 0:
			rec.items[index] = ItemInstance.new(recipe.result)
			_play_sfx(AudioCues.LEVEL_UP)
			_refresh_live(rec)
			return true
	if rec.equip_item(stack):
		_play_sfx(AudioCues.UNIT_PLACE)
		_refresh_live(rec)
		return true
	return false


## Day thay doi trang bi sang BattleUnitData neu unit dang trong tran.
func _refresh_live(rec: UnitRec) -> void:
	var handler := _resolve_battle_handler()
	if handler != null:
		handler.refresh_unit_items(rec)


## BattleHandler cua scene (tao luc chay boi UnitSpawner), null khi chua co.
func _resolve_battle_handler() -> BattleHandler:
	if _battle_handler == null or not is_instance_valid(_battle_handler):
		_battle_handler = get_node_or_null(
			"../../Units/UnitSpawner/BattleHandler") as BattleHandler
	return _battle_handler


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
	if _scroll_container != null and not _scroll_container.get_global_rect().has_point(global_pos):
		return -1
	for i in _slot_views.size():
		var view := _slot_views[i]
		if view.is_visible_in_tree() and view.get_global_rect().has_point(global_pos):
			return i
	return -1


func _unit_at(global_pos: Vector2) -> UnitRec:
	var best: UnitRec = null
	var best_d := DROP_ACCEPT_RADIUS
	# 1) Unit dang nam tren luoi (arena + bench). Dung vung nhan chuot giong luc
	# keo unit, nen tha len dau / than / chan deu trung (truoc day chi tinh dung
	# 1 o nen tha lech len tren la rot vao o khac -> khong gan duoc item).
	for area: PlayArea in play_areas:
		if area == null or area.grid == null:
			continue
		for rec: UnitRec in area.grid.get_all_units():
			if rec == null:
				continue
			var d := rec.distance_to_pick(global_pos)
			if d < best_d:
				best_d = d
				best = rec
	if best != null:
		return best

	# 2) Trong tran: arena da bi tam go khoi luoi, unit chay theo BattleUnitData.
	# Van cho mac item: tim theo vi tri dang chien dau roi tra ve record goc.
	var handler := _resolve_battle_handler()
	if handler != null:
		for data: BattleUnitData in handler.player_units:
			if data == null or data.is_dead() or data.source_rec == null:
				continue
			var d := UnitRec.pick_distance(data.pos, global_pos)
			if d < best_d:
				best_d = d
				best = data.source_rec
	return best


func _over_sell(global_pos: Vector2) -> bool:
	var sp := _resolve_sell_place()
	if sp != null and is_instance_valid(sp):
		var w_pos := sp.get_global_mouse_position()
		if sp.contains(w_pos, 16.0) or sp.contains(global_pos, 16.0):
			return true
	if sell_area != null:
		if sell_area.is_tile_in_bounds(sell_area.get_tile_from_global(global_pos)):
			return true
		if is_instance_valid(sell_area) and sell_area.is_inside_tree():
			var w_pos := sell_area.get_global_mouse_position()
			if sell_area.is_tile_in_bounds(sell_area.get_tile_from_global(w_pos)):
				return true
	return false


## Tim SellPlace cua scene (duoc gan qua Inspector hoac hud_bootstrap, hoac tu tim trong scene).
func _resolve_sell_place() -> SellPlace:
	if sell_place != null and is_instance_valid(sell_place):
		return sell_place
	if sell_area != null and is_instance_valid(sell_area):
		var parent := sell_area.get_parent() as SellPlace
		if parent != null:
			sell_place = parent
			return sell_place
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		sell_place = tree.current_scene.get_node_or_null("SellPlace") as SellPlace
		if sell_place == null:
			sell_place = tree.current_scene.find_child("SellPlace", true, false) as SellPlace
	return sell_place


func _on_item_right_clicked(item_owner: Object, item_index: int) -> void:
	var rec := item_owner as UnitRec
	if rec == null:
		# Trong tran icon ve theo BattleUnitData -> doi ve record goc.
		var data := item_owner as BattleUnitData
		if data != null:
			rec = data.source_rec
	if rec == null:
		return
	var stack := rec.remove_item_at(item_index)
	if stack == null:
		return
	var slot := item_bench.add_item(stack)
	if slot < 0:
		rec.items.insert(item_index, stack)
		_flash_hint("Inventory is full, cannot unequip!")
		return
	ensure_slot_visible(slot)
	_refresh_live(rec)
	_play_sfx(AudioCues.UNIT_PLACE)


## Ban unit co trang bi: dua toan bo item tren unit ve tui. Tui day thi phan du
## duoc ban lay vang (khong de mat item vi unit da bi thu hoi).
func on_unit_sold(rec: UnitRec, _gold: int = 0) -> void:
	if rec == null or item_bench == null:
		return
	var returned := 0
	var spilled := 0
	var spill_gold := 0
	for stack: ItemInstance in rec.items.duplicate():
		if stack == null:
			continue
		var slot := item_bench.add_item(stack)
		if slot >= 0:
			returned += 1
			ensure_slot_visible(slot)
			continue
		spilled += 1
		if stack.item != null:
			spill_gold += maxi(stack.item.sell_value, 1)
	rec.items.clear()
	if spill_gold > 0 and player_stats != null:
		player_stats.gold += spill_gold
	if spilled > 0:
		_flash_hint("Inventory full: %d item(s) auto-sold." % spilled)
	if returned > 0:
		_play_sfx(AudioCues.UNIT_PLACE)


func _connect_combiner() -> void:
	var root := get_tree().current_scene if is_inside_tree() else null
	if root != null:
		var combiner := root.find_child("UnitCombiner", true, false) as UnitCombiner
		if combiner != null:
			combiner.item_shop_ui = self
			if not combiner.combined.is_connected(on_unit_combined):
				combiner.combined.connect(on_unit_combined)


## Thao toan bo trang bi cua cac unit khi ghep (survivor + consumed) ve tui do (item_bench)
## de khong bi mat trang bi.
func on_unit_combined(survivor: UnitRec, consumed: Array[UnitRec]) -> void:
	if item_bench == null:
		return
	var all_units: Array[UnitRec] = []
	if survivor != null:
		all_units.append(survivor)
	if consumed != null:
		for rec: UnitRec in consumed:
			if rec != null and not all_units.has(rec):
				all_units.append(rec)

	var has_any_items := false
	for rec: UnitRec in all_units:
		if not rec.items.is_empty():
			has_any_items = true
			break
	if not has_any_items:
		return

	if _drag_stack != null:
		_cancel_drag()

	var returned := 0
	var spilled := 0
	var spill_gold := 0
	for rec: UnitRec in all_units:
		if rec.items.is_empty():
			continue
		var unit_items: Array[ItemInstance] = rec.items.duplicate()
		rec.items.clear()
		for stack: ItemInstance in unit_items:
			if stack == null:
				continue
			var slot := item_bench.add_item(stack)
			if slot >= 0:
				returned += 1
				ensure_slot_visible(slot)
				continue
			# Neu tui do day, gan lai vao survivor neu survivor con cho (< 3 mon)
			if survivor != null and survivor.can_equip_item():
				survivor.equip_item(stack)
				continue
			# Khong con cho nao chua: quy doi ra vang tranh mat trang bi
			spilled += 1
			if stack.item != null:
				spill_gold += maxi(stack.item.sell_value, 1)

	if spill_gold > 0 and player_stats != null:
		player_stats.gold += spill_gold
	if spilled > 0:
		_flash_hint("Inventory full: %d item(s) auto-sold." % spilled)
	if returned > 0:
		_play_sfx(AudioCues.UNIT_PLACE)
	if survivor != null:
		_refresh_live(survivor)
	if item_field != null:
		item_field.mark_dirty()


func _play_sfx(stream: AudioStream) -> void:
	var player := get_node_or_null("/root/SFXPlayer")
	if player != null and stream != null:
		player.play(stream)
