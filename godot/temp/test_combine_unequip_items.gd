extends Node
## Test combine unequip: Thao trang bi tat ca unit khi ghep ve tui do (item_bench) de tranh mat item.

const ARENA_SCENE := preload("res://scenes/arena/arena.tscn")
const KNIGHT_STATS := preload("res://data/units/knight.tres")

var _ok := 0
var _fail := 0


func _assert(condition: bool, message: String) -> void:
	if condition:
		_ok += 1
		print("  ok: %s" % message)
	else:
		_fail += 1
		print("  FAIL: %s" % message)


func _ready() -> void:
	print("\n=== test_combine_unequip_items ===")
	await _test_standalone_combine_unequips_all()
	await _test_partial_equip_combine()
	await _test_full_bench_re_equips_survivor()
	await _test_real_arena_combine_unequip()
	_finish()


func _test_standalone_combine_unequips_all() -> void:
	print("\n-- Test Standalone Combine Unequips All Items to ItemBench --")
	var item_db := load("res://data/items/item_db.tres") as ItemDB
	var item_bench := ItemBench.new(12)
	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	add_child(ui)
	await get_tree().process_frame

	var u1 := UnitRec.new(KNIGHT_STATS)
	var u2 := UnitRec.new(KNIGHT_STATS)
	var u3 := UnitRec.new(KNIGHT_STATS)
	u1.id = 1
	u2.id = 2
	u3.id = 3

	var sword_res: Item = item_db.get_item(&"sword")
	var belt_res: Item = item_db.get_item(&"belt")
	var gauntlet_res: Item = item_db.get_item(&"gauntlet")

	u1.equip_item(ItemInstance.new(sword_res))
	u2.equip_item(ItemInstance.new(belt_res))
	u3.equip_item(ItemInstance.new(gauntlet_res))

	_assert(u1.items.size() == 1, "u1 has 1 item initially")
	_assert(u2.items.size() == 1, "u2 has 1 item initially")
	_assert(u3.items.size() == 1, "u3 has 1 item initially")
	_assert(item_bench.count() == 0, "item_bench initially empty")

	var combiner := UnitCombiner.new()
	add_child(combiner)
	combiner.item_shop_ui = ui

	# Combine u1, u2, u3
	var consumed: Array[UnitRec] = [u2, u3]
	ui.on_unit_combined(u1, consumed)

	_assert(u1.items.size() == 0, "u1 items unequipped (count = 0)")
	_assert(u2.items.size() == 0, "u2 items unequipped (count = 0)")
	_assert(u3.items.size() == 0, "u3 items unequipped (count = 0)")
	_assert(item_bench.count() == 3, "item_bench received all 3 items (count = 3)")

	var found_sword := false
	var found_belt := false
	var found_gauntlet := false
	for slot in item_bench.slots:
		if slot != null and slot.item != null:
			if slot.item.id == &"sword":
				found_sword = true
			elif slot.item.id == &"belt":
				found_belt = true
			elif slot.item.id == &"gauntlet":
				found_gauntlet = true
	_assert(found_sword and found_belt and found_gauntlet, "All 3 distinct items found in item_bench")

	combiner.queue_free()
	ui.queue_free()
	await get_tree().process_frame


func _test_partial_equip_combine() -> void:
	print("\n-- Test Partial Equip Combine (Only Consumed Unit Has Item) --")
	var item_db := load("res://data/items/item_db.tres") as ItemDB
	var item_bench := ItemBench.new(12)
	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	add_child(ui)
	await get_tree().process_frame

	var u1 := UnitRec.new(KNIGHT_STATS)
	var u2 := UnitRec.new(KNIGHT_STATS)
	var u3 := UnitRec.new(KNIGHT_STATS)

	var dagger_res: Item = item_db.get_item(&"dagger")
	u2.equip_item(ItemInstance.new(dagger_res))

	_assert(u1.items.size() == 0, "u1 has 0 items")
	_assert(u2.items.size() == 1, "u2 has 1 item")
	_assert(u3.items.size() == 0, "u3 has 0 items")

	ui.on_unit_combined(u1, [u2, u3])

	_assert(u1.items.size() == 0, "Survivor u1 still has 0 items")
	_assert(u2.items.size() == 0, "Consumed u2 items unequipped")
	_assert(item_bench.count() == 1, "item_bench received 1 item")
	_assert(item_bench.slots[0] != null and item_bench.slots[0].item.id == &"dagger", "Returned item is dagger")

	ui.queue_free()
	await get_tree().process_frame


func _test_full_bench_re_equips_survivor() -> void:
	print("\n-- Test Full Bench Fallback Re-equips Survivor --")
	var item_db := load("res://data/items/item_db.tres") as ItemDB
	var item_bench := ItemBench.new(12)
	var filler: Item = item_db.get_item(&"belt")
	for i in 12:
		item_bench.add_item(ItemInstance.new(filler))
	_assert(item_bench.count() == 12, "item_bench is 100% full (12 items)")

	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	add_child(ui)
	await get_tree().process_frame

	var u1 := UnitRec.new(KNIGHT_STATS)
	var u2 := UnitRec.new(KNIGHT_STATS)
	var u3 := UnitRec.new(KNIGHT_STATS)

	var sword_res: Item = item_db.get_item(&"sword")
	var gauntlet_res: Item = item_db.get_item(&"gauntlet")
	u1.equip_item(ItemInstance.new(sword_res))
	u2.equip_item(ItemInstance.new(gauntlet_res))

	ui.on_unit_combined(u1, [u2, u3])

	_assert(u1.items.size() == 2, "Survivor re-equipped with 2 items because bench was full")
	_assert(u2.items.size() == 0, "Consumed u2 items cleared")
	_assert(item_bench.count() == 12, "item_bench remained at 12")

	ui.queue_free()
	await get_tree().process_frame


func _test_real_arena_combine_unequip() -> void:
	print("\n-- Test Full Arena Auto Combine Unequip --")
	var arena := ARENA_SCENE.instantiate()
	add_child(arena)
	await get_tree().process_frame
	await get_tree().process_frame

	var hud := arena.get_node_or_null("HUD") as CanvasLayer
	_assert(hud != null, "HUD exists in Arena")
	var item_shop := hud.get_node_or_null("ItemShopUI") as ItemShopUI
	_assert(item_shop != null, "ItemShopUI exists in HUD")
	_assert(item_shop.item_bench != null, "ItemBench exists")

	var spawner := arena.find_child("UnitSpawner", true, false) as UnitSpawner
	_assert(spawner != null, "UnitSpawner exists")
	var combiner := spawner.get_combiner()
	_assert(combiner != null, "UnitCombiner exists in Spawner")
	_assert(combiner.item_shop_ui == item_shop, "Combiner has item_shop_ui reference")

	var bench := arena.find_child("BenchPlayArea", true, false) as PlayArea
	_assert(bench != null, "BenchPlayArea exists")

	# Clean existing units on bench to have clean test state
	for rec in spawner.get_all_records():
		spawner.despawn(rec)
	await get_tree().process_frame

	var item_bench_before := item_shop.item_bench.count()
	_assert(item_bench_before > 0, "Inventory has initial items (got %d)" % item_bench_before)

	# Take 1 item from bench and equip to unit 1
	var item_stack: ItemInstance = item_shop.item_bench.take_at(0)
	_assert(item_stack != null, "Took item from bench slot 0")

	# Spawn 3 Knights on bench
	var r1 := spawner.spawn_unit(KNIGHT_STATS)
	var r2 := spawner.spawn_unit(KNIGHT_STATS)
	_assert(r1 != null and r2 != null, "Spawned 2 Knights on bench")

	r1.equip_item(item_stack)
	_assert(r1.items.size() == 1, "Knight 1 equipped with item")
	_assert(item_shop.item_bench.count() == item_bench_before - 1, "Item bench count decreased by 1")

	# Spawn 3rd Knight -> triggers auto combine
	var r3 := spawner.spawn_unit(KNIGHT_STATS)
	_assert(r3 != null, "Spawned 3rd Knight")

	# Wait for buffer time and combine animation
	await get_tree().create_timer(UnitCombiner.BUFFER_TIME + 0.1).timeout
	await get_tree().process_frame
	await get_tree().process_frame

	var all := spawner.get_all_records()
	_assert(all.size() == 1, "3 Knights merged into 1 Knight (got %d)" % all.size())
	_assert(all[0].stats.tier == 2, "Survivor Knight is tier 2")
	_assert(all[0].items.size() == 0, "Survivor Knight items unequipped (count = 0)")
	_assert(item_shop.item_bench.count() == item_bench_before, "Item returned to item_bench (count restored to %d)" % item_bench_before)

	arena.queue_free()
	await get_tree().process_frame


func _finish() -> void:
	print("\n=== %d ok / %d FAIL ===" % [_ok, _fail])
	if _fail > 0:
		get_tree().quit(1)
	else:
		get_tree().quit(0)
