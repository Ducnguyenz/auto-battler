extends Node
## Test Item SellPlace: Tai su dung vung ban tuong SellPlace de ban trang bi voi day du visual (border, tile highlight, badge preview, sell burst, am thanh) va quick sell.

const ARENA_SCENE := preload("res://scenes/arena/arena.tscn")
const DEFAULT_DB := "res://data/items/item_db.tres"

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
	print("\n=== test_item_sell_place ===")
	await _test_sell_place_item_drag_lifecycle()
	await _test_sell_place_hover_modulate()
	await _test_sell_item_direct()
	await _test_item_shop_ui_drag_drop_to_sell_place()
	await _test_item_shop_ui_drag_cancel_returns_to_bench()
	await _test_item_shop_ui_quick_sell_while_dragging()
	await _test_item_shop_ui_quick_sell_at_slot()
	await _test_real_arena_integration()
	_finish()


func _finish() -> void:
	print("\n=== %d ok / %d FAIL ===" % [_ok, _fail])
	if _fail > 0:
		push_error("Co %d test that bai!" % _fail)
	get_tree().quit(0 if _fail == 0 else 1)


func _make_mock_sell_place() -> SellPlace:
	var sp := SellPlace.new()
	sp.name = "SellPlace"
	sp.position = Vector2(400, 600)
	sp.zone_size = Vector2(120, 60)

	var grid := UnitGrid.new()
	grid.name = "SellUnitGrid"
	grid.size = Vector2i(1, 1)
	sp.add_child(grid)

	var area := PlayArea.new()
	area.name = "SellPlayArea"
	area.grid = grid
	area.tile_size = Vector2i(120, 60)
	sp.add_child(area)
	sp.area = area

	var border := AreaBorder.new()
	border.name = "SellAreaBorder"
	border.play_area = area
	border.enabled = false
	sp.add_child(border)
	area.area_border = border

	var highlight := TileHighlighter.new()
	highlight.name = "SellTileHighlight"
	highlight.play_area = area
	highlight.enabled = false
	sp.add_child(highlight)
	area.tile_highlighter = highlight

	var badge := Control.new()
	badge.name = "Badge"
	badge.visible = false
	var price_lbl := Label.new()
	price_lbl.name = "Price"
	badge.add_child(price_lbl)
	sp.add_child(badge)
	sp.badge = badge
	sp.price_label = price_lbl

	var stats := PlayerStats.new()
	stats.gold = 10
	sp.player_stats = stats

	return sp


func _test_sell_place_item_drag_lifecycle() -> void:
	print("\n-- Test SellPlace Item Drag Lifecycle (Border, Tile Highlight, Badge) --")
	var sp := _make_mock_sell_place()
	add_child(sp)
	await get_tree().process_frame

	var item := Item.new()
	item.name = "Test Sword"
	item.sell_value = 5
	var stack := ItemInstance.new(item)

	_assert(not sp.badge.visible, "Badge is initially hidden")
	_assert(not sp.area.area_border.enabled, "Area border initially disabled")
	_assert(not sp.area.tile_highlighter.enabled, "Tile highlighter initially disabled")

	# Bat dau keo item
	sp.begin_item_drag(stack)
	_assert(sp.badge.visible, "Badge is visible during item drag")
	_assert(sp.price_label.text == "5", "Badge price label displays item sell value (5)")
	_assert(sp.area.area_border.enabled, "Area border is enabled during item drag")
	_assert(sp.area.tile_highlighter.enabled, "Tile highlighter is enabled during item drag")

	# Ket thuc keo
	sp.end_item_drag()
	_assert(not sp.badge.visible, "Badge is hidden after drag end")
	_assert(not sp.area.area_border.enabled, "Area border is disabled after drag end")
	_assert(not sp.area.tile_highlighter.enabled, "Tile highlighter is disabled after drag end")

	sp.queue_free()
	await get_tree().process_frame


func _test_sell_place_hover_modulate() -> void:
	print("\n-- Test SellPlace Item Hover Modulate (Dim outside, White inside) --")
	var sp := _make_mock_sell_place()
	add_child(sp)
	await get_tree().process_frame

	var item := Item.new()
	item.sell_value = 3
	var stack := ItemInstance.new(item)

	sp.begin_item_drag(stack)

	# Di chuot o ngoai vung ban (0, 0)
	sp.update_item_drag(Vector2(0, 0))
	_assert(sp.badge.modulate == SellPlace.BADGE_DIM, "Badge is dimmed when mouse is outside SellPlace")

	# Di chuot vao trong vung ban (tam cua vung ban)
	var center := sp.get_zone_rect().get_center()
	sp.update_item_drag(center)
	_assert(sp.badge.modulate == Color.WHITE, "Badge is bright white when mouse is inside SellPlace")

	sp.end_item_drag()
	sp.queue_free()
	await get_tree().process_frame


func _test_sell_item_direct() -> void:
	print("\n-- Test SellPlace.sell_item (Gold, Burst Effect, SFX, Signal) --")
	var sp := _make_mock_sell_place()
	add_child(sp)
	await get_tree().process_frame

	var item := Item.new()
	item.sell_value = 8
	var stack := ItemInstance.new(item)

	var signal_data := {
		"fired": false,
		"inst": null,
		"gold": 0
	}
	sp.item_sold.connect(func(inst: ItemInstance, g: int) -> void:
		signal_data["fired"] = true
		signal_data["inst"] = inst
		signal_data["gold"] = g)

	sp.begin_item_drag(stack)
	var center := sp.get_zone_rect().get_center()
	var ok: bool = sp.sell_item(stack, center)

	_assert(ok, "sell_item returned true")
	_assert(sp.player_stats.gold == 18, "Player gold increased from 10 to 18 (+8)")
	_assert(signal_data["fired"], "item_sold signal was emitted")
	_assert(signal_data["inst"] == stack, "Signal emitted with correct ItemInstance")
	_assert(signal_data["gold"] == 8, "Signal emitted with correct gold amount (8)")
	_assert(not sp.badge.visible, "Badge hidden after sell")
	_assert(not sp.area.area_border.enabled, "Highlighters disabled after sell")

	# Kiem tra SellBurst effect da duoc tao
	var burst := sp.get_node_or_null("SellBurst") as SellBurst
	_assert(burst != null, "SellBurst node spawned under SellPlace")

	sp.queue_free()
	await get_tree().process_frame


func _test_item_shop_ui_drag_drop_to_sell_place() -> void:
	print("\n-- Test ItemShopUI Drag Drop to SellPlace --")
	var sp := _make_mock_sell_place()
	add_child(sp)

	var item_db := load(DEFAULT_DB) as ItemDB
	var item_bench := ItemBench.new(8)
	var sword_res := item_db.get_item(&"sword")
	_assert(sword_res != null, "Found sword in item_db")

	var sword_inst := ItemInstance.new(sword_res)
	item_bench.add_item(sword_inst)

	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	ui.player_stats = sp.player_stats
	ui.sell_place = sp
	add_child(ui)
	await get_tree().process_frame

	_assert(item_bench.count() == 1, "Bench has 1 item initially")
	_assert(sp.player_stats.gold == 10, "Gold initially 10")

	# Bat dau keo tu slot 0
	ui.begin_drag_from_slot(0)
	_assert(ui._drag_stack == sword_inst, "UI dragging sword_inst")
	_assert(sp.badge.visible, "SellPlace badge visible during UI drag")
	_assert(sp.price_label.text == str(sword_res.sell_value), "Badge shows sword sell value")

	# Tha vao vung ban
	var center := sp.get_zone_rect().get_center()
	ui._drop_at(center)

	_assert(ui._drag_stack == null, "UI drag ended")
	_assert(item_bench.count() == 0, "Item removed from bench")
	_assert(sp.player_stats.gold == 10 + sword_res.sell_value, "Gold credited correctly for sold item")
	_assert(not sp.badge.visible, "Badge hidden after drop")
	_assert(not sp.area.area_border.enabled, "Highlighters disabled after drop")

	ui.queue_free()
	sp.queue_free()
	await get_tree().process_frame


func _test_item_shop_ui_drag_cancel_returns_to_bench() -> void:
	print("\n-- Test ItemShopUI Drag Cancel Returns to Bench --")
	var sp := _make_mock_sell_place()
	add_child(sp)

	var item_db := load(DEFAULT_DB) as ItemDB
	var item_bench := ItemBench.new(8)
	var belt_res := item_db.get_item(&"belt")
	var belt_inst := ItemInstance.new(belt_res)
	item_bench.add_item(belt_inst)

	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	ui.player_stats = sp.player_stats
	ui.sell_place = sp
	add_child(ui)
	await get_tree().process_frame

	ui.begin_drag_from_slot(0)
	_assert(item_bench.slots[0] == null, "Item taken from slot during drag")
	_assert(sp.badge.visible, "SellPlace badge visible during drag")

	# Huy keo
	ui._cancel_drag()
	_assert(ui._drag_stack == null, "Drag cancelled")
	_assert(item_bench.slots[0] == belt_inst, "Item safely returned to slot 0")
	_assert(not sp.badge.visible, "SellPlace badge hidden after cancel")
	_assert(not sp.area.area_border.enabled, "SellPlace highlighters turned off")

	ui.queue_free()
	sp.queue_free()
	await get_tree().process_frame


func _test_item_shop_ui_quick_sell_while_dragging() -> void:
	print("\n-- Test ItemShopUI Quick Sell (Key S) While Dragging --")
	var sp := _make_mock_sell_place()
	add_child(sp)

	var item_db := load(DEFAULT_DB) as ItemDB
	var item_bench := ItemBench.new(8)
	var dagger_res := item_db.get_item(&"dagger")
	var dagger_inst := ItemInstance.new(dagger_res)
	item_bench.add_item(dagger_inst)

	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	ui.player_stats = sp.player_stats
	ui.sell_place = sp
	add_child(ui)
	await get_tree().process_frame

	var gold_before := sp.player_stats.gold
	ui.begin_drag_from_slot(0)
	_assert(ui._drag_stack != null, "Dragging dagger")

	# Nhan phim S (action quick_sell)
	var event := InputEventAction.new()
	event.action = "quick_sell"
	event.pressed = true
	ui._input(event)

	_assert(ui._drag_stack == null, "Drag ended after quick sell")
	_assert(item_bench.count() == 0, "Item removed from bench")
	_assert(sp.player_stats.gold == gold_before + dagger_res.sell_value, "Gold credited from quick sell")
	_assert(not sp.badge.visible, "Badge hidden after quick sell")

	ui.queue_free()
	sp.queue_free()
	await get_tree().process_frame


func _test_item_shop_ui_quick_sell_at_slot() -> void:
	print("\n-- Test ItemShopUI Quick Sell At Slot (No Drag Needed) --")
	var sp := _make_mock_sell_place()
	add_child(sp)

	var item_db := load(DEFAULT_DB) as ItemDB
	var item_bench := ItemBench.new(8)
	var sword_res := item_db.get_item(&"sword")
	var sword_inst := ItemInstance.new(sword_res)
	item_bench.add_item(sword_inst)

	var ui := ItemShopUI.new()
	ui.item_db = item_db
	ui.item_bench = item_bench
	ui.player_stats = sp.player_stats
	ui.sell_place = sp
	add_child(ui)
	await get_tree().process_frame

	var gold_before := sp.player_stats.gold
	_assert(item_bench.count() == 1, "Bench has 1 item before quick_sell_at_slot")

	var sold := ui.quick_sell_at_slot(0)
	_assert(sold, "quick_sell_at_slot returned true")
	_assert(item_bench.count() == 0, "Item removed from bench")
	_assert(sp.player_stats.gold == gold_before + sword_res.sell_value, "Gold credited correctly")
	_assert(not sp.badge.visible, "Badge remains hidden after slot sell")

	ui.queue_free()
	sp.queue_free()
	await get_tree().process_frame


func _test_real_arena_integration() -> void:
	print("\n-- Test Real Arena Integration (arena.tscn + hud_bootstrap + ItemShopUI + SellPlace) --")
	var arena := ARENA_SCENE.instantiate()
	add_child(arena)
	await get_tree().process_frame

	var sell_place := arena.get_node_or_null("SellPlace") as SellPlace
	_assert(sell_place != null, "SellPlace exists in Arena")
	_assert(sell_place.badge != null, "SellPlace has Badge")
	_assert(sell_place.price_label != null, "SellPlace has Price Label")

	var hud := arena.get_node_or_null("HUD") as CanvasLayer
	_assert(hud != null, "HUD exists in Arena")

	var ui := hud.get_node_or_null("ItemShopUI") as ItemShopUI
	_assert(ui != null, "ItemShopUI added to HUD by hud_bootstrap")
	_assert(ui.sell_place == sell_place, "ItemShopUI.sell_place linked to Arena's SellPlace")
	_assert(ui.item_bench != null, "ItemShopUI.item_bench exists")
	_assert(ui.item_bench.count() > 0, "Inventory has initial items (got %d)" % ui.item_bench.count())

	var initial_item_count := ui.item_bench.count()
	var initial_gold := sell_place.player_stats.gold
	var item_to_sell := ui.item_bench.slots[0]
	var item_sell_val := item_to_sell.item.sell_value

	# Bat dau keo item trong Arena that
	ui.begin_drag_from_slot(0)
	_assert(sell_place.badge.visible, "Arena SellPlace badge becomes visible when dragging item")
	_assert(sell_place.price_label.text == str(item_sell_val), "Arena SellPlace badge shows item sell value")
	_assert(sell_place.area.area_border.enabled, "Arena SellPlace border highlighted")

	# Tha vao giua SellPlace
	var sell_center := sell_place.get_zone_rect().get_center()
	ui._drop_at(sell_center)

	_assert(ui._drag_stack == null, "Drag ended successfully")
	_assert(ui.item_bench.count() == initial_item_count - 1, "Item count decreased by 1")
	_assert(sell_place.player_stats.gold == initial_gold + item_sell_val, "Player gold increased by item sell value")
	_assert(not sell_place.badge.visible, "Arena SellPlace badge hidden after sell")
	_assert(not sell_place.area.area_border.enabled, "Arena SellPlace border disabled after sell")

	arena.queue_free()
	await get_tree().process_frame
