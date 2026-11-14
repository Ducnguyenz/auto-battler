extends Node
## Gan UI mo rong (trait panel + team size + nut bat dau tran) vao HUD luc chay.
##
## Ly do khong sua arena.tscn: file scene dang duoc bao ve. Autoload nay lang
## nghe SceneTree, khi thay CanvasLayer ten "HUD" thi tu tim ArenaUnitGrid va
## them cac Control vao. Nho vay khong can sua scene nao.

const TRAITS_SCENE := preload("res://scenes/traits/traits.tscn")
const TEAM_SIZE_SCENE := preload("res://scenes/team_size_ui/team_size_ui.tscn")
const START_BATTLE_SCENE := preload("res://scenes/start_battle_button/start_battle_button.tscn")
const BATTLE_RESULT_SCENE := preload("res://scenes/battle_result_ui/battle_result_ui.tscn")
const PLAYER_STATS := preload("res://data/player/player_stats.tres")

const TRAITS_NODE := "Traits"
const TEAM_SIZE_NODE := "TeamSizeUI"
const START_BATTLE_NODE := "StartBattleButton"
const ITEM_SHOP_NODE := "ItemShopUI"
const ITEM_FIELD_NODE := "ItemField"
const TOOLTIP_TRIGGER_NODE := "TooltipTrigger"
const BATTLE_RESULT_NODE := "BattleResultUI"


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	get_tree().process_frame.connect(_try_attach_current_scene)


func _on_node_added(node: Node) -> void:
	if node is CanvasLayer and node.name == "HUD":
		_attach_to_hud.call_deferred(node)


## Truong hop scene chinh da duoc them vao truoc khi autoload kip nghe
## `node_added` (hay gap khi bam F5 thang vao arena.tscn).
func _try_attach_current_scene() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var hud := scene.get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		return
	if _attach_to_hud(hud):
		get_tree().process_frame.disconnect(_try_attach_current_scene)


## Tra ve true khi HUD da co du cac UI (hoac vua duoc them).
func _attach_to_hud(hud: CanvasLayer) -> bool:
	if not is_instance_valid(hud):
		return false
	var arena := hud.get_parent()
	if arena == null:
		return false
	var grid := arena.get_node_or_null("Fields/ArenaUnitGrid") as UnitGrid
	if grid == null:
		return false

	var stats := _get_player_stats(hud)
	var handler := _get_battle_handler(arena)
	if hud.get_node_or_null(TEAM_SIZE_NODE) == null:
		_add_team_size(hud, grid, stats, handler)
	if hud.get_node_or_null(TRAITS_NODE) == null:
		_add_traits(hud, grid)
	if hud.get_node_or_null(START_BATTLE_NODE) == null:
		_add_start_battle(hud, arena, grid, stats)
	if hud.get_node_or_null(ITEM_SHOP_NODE) == null:
		_add_item_shop(hud, arena, stats, handler)
	if hud.get_node_or_null(TOOLTIP_TRIGGER_NODE) == null:
		_add_tooltip_trigger(hud, arena, handler)
	if hud.get_node_or_null(BATTLE_RESULT_NODE) == null:
		_add_battle_result(hud, handler)
	var shop := hud.get_node_or_null("Shop") as Shop
	if shop != null and handler != null:
		if shop.game_state == null:
			shop.game_state = handler.game_state
		shop.connect_battle_handler(handler)
	if handler != null and handler.has_method("is_debug_ui_active") and handler.is_debug_ui_active():
		hud.visible = false
	return true


## Handler duoc UnitSpawner tao luc ready; co the chua co trong scene test.
func _get_battle_handler(arena: Node) -> BattleHandler:
	if arena == null:
		return null
	var spawner := arena.get_node_or_null("Units/UnitSpawner") as UnitSpawner
	if spawner == null:
		spawner = arena.find_child("UnitSpawner", true, false) as UnitSpawner
	if spawner == null:
		return null
	return spawner.get_node_or_null("BattleHandler") as BattleHandler


## Uu tien stats cua Shop de TeamSizeUI luon khop voi vang/level dang dung.
func _get_player_stats(hud: CanvasLayer) -> PlayerStats:
	var shop := hud.get_node_or_null("Shop") as Shop
	if shop != null and shop.player_stats != null:
		return shop.player_stats
	return PLAYER_STATS


func _add_team_size(hud: CanvasLayer, grid: UnitGrid, stats: PlayerStats,
		handler: BattleHandler) -> void:
	var team_size := TEAM_SIZE_SCENE.instantiate() as TeamSizeUI
	team_size.name = TEAM_SIZE_NODE
	team_size.player_stats = stats
	team_size.arena_grid = grid
	team_size.battle_handler = handler
	hud.add_child(team_size)
	team_size.anchor_left = 0.5
	team_size.anchor_right = 0.5
	team_size.offset_left = -94.0
	team_size.offset_right = -18.0
	team_size.offset_top = 2.0
	team_size.offset_bottom = 42.0
	team_size.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _add_traits(hud: CanvasLayer, grid: UnitGrid) -> void:
	var traits := TRAITS_SCENE.instantiate() as Traits
	traits.name = TRAITS_NODE
	traits.arena_grid = grid
	hud.add_child(traits)


func _add_start_battle(hud: CanvasLayer, arena: Node, grid: UnitGrid,
		stats: PlayerStats) -> void:
	var spawner := arena.get_node_or_null("Units/UnitSpawner") as UnitSpawner
	if spawner == null or spawner.game_state == null:
		return
	var handler := spawner.get_node_or_null("BattleHandler") as BattleHandler
	var button := START_BATTLE_SCENE.instantiate() as StartBattleButton
	button.name = START_BATTLE_NODE
	button.game_state = spawner.game_state
	button.player_stats = stats
	button.arena_grid = grid
	button.battle_handler = handler
	hud.add_child(button)
	button.anchor_left = 0.5
	button.anchor_right = 0.5
	button.offset_left = -14.0
	button.offset_right = 94.0
	button.offset_top = 2.0
	button.offset_bottom = 42.0
	button.grow_horizontal = Control.GROW_DIRECTION_BOTH


## Ep12-13: icon trang bi (MultiMesh, duoi Units) + UI item kieu shop o cot trai.
##
## Icon phai nam trong cay world (Units) de bam theo unit; UI nam trong HUD.
## Khong sua arena.tscn: ca hai deu duoc gan luc chay, giong Traits/TeamSize.
func _add_item_shop(hud: CanvasLayer, arena: Node, stats: PlayerStats,
		handler: BattleHandler) -> void:
	var units := arena.get_node_or_null("Units")
	var item_field: ItemField = null
	if units != null:
		item_field = units.get_node_or_null(ITEM_FIELD_NODE) as ItemField
		if item_field == null:
			item_field = ItemField.new()
			item_field.name = ITEM_FIELD_NODE
			item_field.battle_handler = handler
			item_field.play_areas = _prep_areas(arena)
			units.add_child(item_field)

	var ui := ItemShopUI.new()
	ui.name = ITEM_SHOP_NODE
	ui.position = Vector2(4, 292)
	ui.size = Vector2(216, 424)
	ui.player_stats = stats
	ui.game_state = _get_game_state(arena)
	ui.item_field = item_field
	ui.play_areas = _prep_areas(arena)
	ui.sell_area = arena.get_node_or_null(
		"SellPlace/SellPlayArea") as PlayArea

	# Cap san vao inventory: 4 Belt va 6 Hastened Foot
	var belt_res: Item = load("res://data/items/belt.tres")
	var foot_res: Item = load("res://data/items/hastened_foot.tres")
	for i in 4:
		ui.initial_items.append(belt_res)
	for i in 6:
		ui.initial_items.append(foot_res)

	hud.add_child(ui)

	# Ban unit co trang bi -> item quay ve tui (Shop.return_unit chi lo phan unit).
	var sell_place := arena.get_node_or_null("SellPlace") as SellPlace
	ui.sell_place = sell_place
	if sell_place != null and not sell_place.unit_sold.is_connected(ui.on_unit_sold):
		sell_place.unit_sold.connect(ui.on_unit_sold)

	# Gop unit co trang bi -> thao toan bo item ve tui de khong bi mat trang bi.
	var spawner := arena.find_child("UnitSpawner", true, false) as UnitSpawner
	if spawner != null:
		var combiner := spawner.get_combiner() if spawner.has_method("get_combiner") else spawner.get_node_or_null("UnitCombiner") as UnitCombiner
		if combiner != null:
			combiner.item_shop_ui = ui
			if not combiner.combined.is_connected(ui.on_unit_combined):
				combiner.combined.connect(ui.on_unit_combined)


## Cac san cho phep mac item: arena + bench (khong cho enemy).
func _prep_areas(arena: Node) -> Array[PlayArea]:
	var out: Array[PlayArea] = []
	for path: String in ["Fields/ArenaPlayArea", "Fields/BenchPlayArea"]:
		var area := arena.get_node_or_null(path) as PlayArea
		if area != null:
			out.append(area)
	return out


## Ep14: tooltip unit theo HOVER. Khoa hoc gan handler cho tung unit; du an
## khong co node unit nen 1 node duy nhat hoi UnitField/ItemField/BattleHandler
## moi frame (xem custom_nodes/unit_tooltip_trigger.gd).
func _add_tooltip_trigger(hud: CanvasLayer, arena: Node,
		handler: BattleHandler) -> void:
	var trigger := UnitTooltipTrigger.new()
	trigger.name = TOOLTIP_TRIGGER_NODE
	trigger.unit_field = arena.find_child("UnitField", true, false) as UnitField
	trigger.item_field = arena.get_node_or_null("Units/ItemField") as ItemField
	trigger.battle_handler = handler
	trigger.play_areas = _prep_areas(arena)
	hud.add_child(trigger)


func _add_battle_result(hud: CanvasLayer, handler: BattleHandler) -> void:
	var result_ui: Control = BATTLE_RESULT_SCENE.instantiate() as Control
	result_ui.name = BATTLE_RESULT_NODE
	result_ui.set("battle_handler", handler)
	hud.add_child(result_ui)


func _get_game_state(arena: Node) -> GameState:
	var spawner := arena.get_node_or_null("Units/UnitSpawner") as UnitSpawner
	return spawner.game_state if spawner != null else null
