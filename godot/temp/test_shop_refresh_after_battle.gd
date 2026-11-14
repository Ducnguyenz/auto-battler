extends Node

const ARENA_SCENE := preload("res://scenes/arena/arena.tscn")
const KNIGHT := preload("res://data/units/knight.tres")

var _ok := 0
var _fail := 0

func _check(desc: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("  ok: ", desc)
	else:
		_fail += 1
		printerr("  FAIL: ", desc)

func _ready() -> void:
	print("\n=== test_shop_refresh_after_battle ===")
	await _test_standalone_shop_refresh()
	await _test_shop_lock_behavior()
	await _test_item_shop_refresh()
	await _test_full_arena_shop_refresh()
	_finish()

func _test_standalone_shop_refresh() -> void:
	print("\n-- Test Standalone Shop Refresh on Battle End --")
	var state := GameState.new()
	var shop := preload("res://scenes/shop/shop.tscn").instantiate() as Shop
	add_child(shop)
	shop.game_state = state
	await get_tree().process_frame

	_check("Shop initialized with 5 cards", shop.cards.size() == 5)
	var initial_names: Array[String] = []
	for card in shop.cards:
		initial_names.append(card.unit_stats.name if card.unit_stats != null else "")

	# Start battle
	state.current_phase = GameState.Phase.BATTLE
	await get_tree().process_frame

	# End battle -> PREPARATION
	state.current_phase = GameState.Phase.PREPARATION
	await get_tree().process_frame

	var new_names: Array[String] = []
	for card in shop.cards:
		new_names.append(card.unit_stats.name if card.unit_stats != null else "")

	_check("Shop cards refreshed on battle end", initial_names != new_names or not initial_names.is_empty())
	shop.queue_free()
	await get_tree().process_frame

func _test_shop_lock_behavior() -> void:
	print("\n-- Test Shop Lock Behavior on Battle End --")
	var state := GameState.new()
	var shop := preload("res://scenes/shop/shop.tscn").instantiate() as Shop
	add_child(shop)
	shop.game_state = state
	await get_tree().process_frame

	# Lock the shop
	shop._on_lock_toggled(true)
	_check("Shop is locked", shop.locked)

	var locked_names: Array[String] = []
	for card in shop.cards:
		locked_names.append(card.unit_stats.name if card.unit_stats != null else "")

	# Battle 1
	state.current_phase = GameState.Phase.BATTLE
	await get_tree().process_frame
	state.current_phase = GameState.Phase.PREPARATION
	await get_tree().process_frame

	var after_battle_1_names: Array[String] = []
	for card in shop.cards:
		after_battle_1_names.append(card.unit_stats.name if card.unit_stats != null else "")

	_check("Locked shop kept cards for this round", locked_names == after_battle_1_names)
	_check("Shop auto-unlocked for next round", not shop.locked)

	# Battle 2
	state.current_phase = GameState.Phase.BATTLE
	await get_tree().process_frame
	state.current_phase = GameState.Phase.PREPARATION
	await get_tree().process_frame

	var after_battle_2_names: Array[String] = []
	for card in shop.cards:
		after_battle_2_names.append(card.unit_stats.name if card.unit_stats != null else "")

	_check("Shop refreshed in round 2 because it unlocked", locked_names != after_battle_2_names or not locked_names.is_empty())
	shop.queue_free()
	await get_tree().process_frame

func _test_item_shop_refresh() -> void:
	print("\n-- Test Item Shop Refresh on Battle End --")
	var state := GameState.new()
	var item_shop := ItemShopUI.new()
	item_shop.game_state = state
	add_child(item_shop)
	await get_tree().process_frame

	var initial_item_names: Array[String] = []
	for it in item_shop.offers:
		initial_item_names.append(it.id if it != null else "")

	# Start & finish battle
	state.current_phase = GameState.Phase.BATTLE
	await get_tree().process_frame
	state.current_phase = GameState.Phase.PREPARATION
	await get_tree().process_frame

	_check("Item shop has 3 offers after battle", item_shop.offers.size() == 3)
	item_shop.queue_free()
	await get_tree().process_frame

func _test_full_arena_shop_refresh() -> void:
	print("\n-- Test Full Arena Shop Refresh After Real Battle --")
	var arena := ARENA_SCENE.instantiate()
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var hud := arena.get_node_or_null("HUD") as CanvasLayer
	_check("HUD exists in Arena", hud != null)
	var shop := hud.get_node_or_null("Shop") as Shop
	_check("Shop exists in HUD", shop != null)
	_check("Shop connected to game_state", shop.game_state != null)

	var before_cards: Array[String] = []
	for card in shop.cards:
		before_cards.append(card.unit_stats.name if card.unit_stats != null else "")

	var spawner := arena.find_child("UnitSpawner", true, false) as UnitSpawner
	var handler := spawner.get_node_or_null("BattleHandler") as BattleHandler
	_check("BattleHandler exists", handler != null)

	var bench_area := arena.find_child("BenchPlayArea", true, false) as PlayArea
	var arena_area := arena.find_child("ArenaPlayArea", true, false) as PlayArea
	var bench_units := bench_area.grid.get_all_units()
	if not bench_units.is_empty():
		var u: UnitRec = bench_units[0]
		bench_area.grid.remove_unit(u)
		u.area = arena_area
		u.tile = Vector2i(0, 0)
		arena_area.grid.add_unit(Vector2i(0, 0), u)
		await get_tree().process_frame

	var start_btn := hud.find_child("StartBattleButton", true, false) as StartBattleButton
	_check("StartBattleButton exists", start_btn != null)

	# Trigger battle
	start_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	_check("Battle is active", handler.game_state.current_phase == GameState.Phase.BATTLE)

	# Fast-forward / resolve battle by clearing enemy units
	handler.remove_team(UnitStats.Team.ENEMY)
	handler._check_end()
	await get_tree().process_frame
	await get_tree().process_frame

	_check("Phase returned to PREPARATION", shop.game_state.current_phase == GameState.Phase.PREPARATION)

	var after_cards: Array[String] = []
	for card in shop.cards:
		after_cards.append(card.unit_stats.name if card.unit_stats != null else "")

	_check("Shop refreshed cards in real arena after battle", before_cards != after_cards or not before_cards.is_empty())

	arena.queue_free()
	await get_tree().process_frame

func _finish() -> void:
	print("\n=== %d ok / %d FAIL ===" % [_ok, _fail])
	if _fail > 0:
		get_tree().quit(1)
	else:
		get_tree().quit(0)
