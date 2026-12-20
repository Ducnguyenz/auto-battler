class_name BattleHandler
extends Node
## Điều phối một trận ở mức dữ liệu: gom unit arena, tạo danh sách BattleUnitData, tạm gỡ arena khỏi lưới và hiện BattleField.
## Bench là vùng riêng, vẫn hiện và tương tác bình thường trong trận. Không tạo node cho từng unit.
## Hai sân riêng: arena = sân trái 8x14 của người chơi; enemy_area = sân phải 8x14 chỉ để lấy vị trí cho enemy test. Enemy không bao giờ đặt vào arena của người chơi.
## Trước khi vào trận, arena được kéo đầy từ bench tới giới hạn level (nếu còn chỗ); các unit đã kéo sẽ được trả lại arena sau trận như unit arena bình thường.
## BattleGrid ghép 2 sân thành lưới chung 16x14 (player x 0..7, enemy x 8..15). BattleNavigation BFS + slot/claim trên lưới chung.
## BattleSim tick chọn target/tìm đường/di chuyển/đánh thật (đòn đánh trừ HP thật, HP về 0 thì chết và bị gỡ khỏi trận ngay sau tick).
## BattleLog là sidecar JSONL, mặc định tắt, dùng để train AI sau này.

const ZOMBIE := preload("res://data/enemies/zombie.tres")
## 5 ô enemy test, tính theo lưới local của EnemyPlayArea (8x14).
## Đảo trái/phải so với đội hình cũ để enemy đứng ở nửa sân bên phải.
const ENEMY_TILES: Array[Vector2i] = [
	Vector2i(1, 1),
	Vector2i(0, 2),
	Vector2i(1, 3),
	Vector2i(0, 4),
	Vector2i(1, 5),
	Vector2i(0, 6),
	Vector2i(1, 7),
	Vector2i(0, 8),
	Vector2i(1, 9),
	Vector2i(0, 10),
	Vector2i(1, 11),
	Vector2i(0, 12),
]

## Đội hình enemy mặc định: toàn bộ là Hero và không có trang bị.
const DEFAULT_ENEMY_LOADOUT: Array[Dictionary] = [
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 1),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 2),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 3),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 4),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 5),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 6),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 7),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 8),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 9),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 10),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 11),
		"items": [],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 12),
		"items": [],
	},
]

signal player_won
signal enemy_won
## Phát khi trận đấu kết thúc với kết quả và tóm tắt số liệu (dùng cho UI kết quả và hệ thống game).
signal battle_resolved(result: GameState.BattleResult, summary: Dictionary)
## Số unit của đội hình thay đổi (vào trận / unit chết / kết thúc trận).
signal units_changed

## Số unit tối đa khi không tìm thấy PlayerStats (level 9 = 9 unit).
const DEFAULT_MAX_TEAM_SIZE := 9

## Trạng thái ván đấu dùng chung (phase, kết quả trận).
@export var game_state: GameState
## Sân bên trái của người chơi.
@export var arena: PlayArea
## Sân bên phải của địch. Để trống thì handler thử tìm `Fields/EnemyPlayArea`.
@export var enemy_area: PlayArea
## Bench để tự động kéo unit vào arena trước trận.
@export var bench_area: PlayArea
## Giới hạn unit = level hiện tại của người chơi.
@export var player_stats: PlayerStats
## Âm đòn đánh cận chiến mặc định. Để trống = không phát tiếng.
## Unit có `UnitStats.attack_sound` riêng thì dùng âm đó thay cho âm mặc định này.
@export var attack_sound: AudioStream = AudioCues.SLASH

var battle_field: BattleField
var battle_grid: BattleGrid
var battle_nav: BattleNavigation
var battle_sim: BattleSim
var battle_log: BattleLog
var battle_nav_debug: BattleNavigationDebug
var player_units: Array[BattleUnitData] = []
var enemy_units: Array[BattleUnitData] = []
var _active := false
## Snapshot record arena đã tạm gỡ khỏi lưới lúc vào trận.
var _arena_snapshot: Array[Dictionary] = []


## Dựng BattleField/sim/log và nối tín hiệu thay đổi phase.
func _ready() -> void:
	if battle_field == null:
		battle_field = BattleField.new()
		battle_field.name = "BattleField"
		add_child(battle_field)
	if enemy_area == null:
		enemy_area = get_node_or_null("../../Fields/EnemyPlayArea") as PlayArea
	if game_state != null and not game_state.changed.is_connected(_on_game_state_changed):
		game_state.changed.connect(_on_game_state_changed)
	_clean_up_fight()
	set_process(true)
	battle_nav_debug = BattleNavigationDebug.new()
	battle_nav_debug.name = "BattleNavigationDebug"
	battle_nav_debug.handler = self
	add_child(battle_nav_debug)
	set_debug_ui_visible(_nav_debug_enabled())


## Số unit của đội hình. Lúc chuẩn bị tính theo arena; trong trận lấy từ player_units vì arena đã bị tạm gỡ khỏi lưới (tránh HUD hiện 0).
func player_count() -> int:
	if _active:
		return player_units.size()
	return BattleRoster.count(arena)


## Giới hạn unit theo level hiện tại (level 9 = 9 unit).
func max_team_size() -> int:
	if player_stats != null:
		return maxi(player_stats.level, 1)
	return DEFAULT_MAX_TEAM_SIZE


## Kéo unit từ bench vào arena tới khi đủ giới hạn hoặc bench hết unit. Trả về số unit đã chuyển. Dùng trước khi copy roster vào trận.
func fill_arena_from_bench() -> int:
	if arena == null or arena.grid == null:
		return 0
	var bench := bench_area
	if bench == null:
		var spawner := get_parent() as UnitSpawner
		if spawner != null:
			bench = spawner.bench
	if bench == null or bench.grid == null:
		return 0

	var limit := max_team_size()
	var used := arena.grid.get_all_units().size()
	if used >= limit:
		return 0

	var candidates := bench.grid.get_all_units()
	# Ưu tiên trái sang phải / trên xuống dưới cho ổn định, để test và AI dễ đọc.
	candidates.sort_custom(func(a: UnitRec, b: UnitRec) -> bool:
		if a.tile.y != b.tile.y:
			return a.tile.y < b.tile.y
		return a.tile.x < b.tile.x)

	var moved := 0
	for rec: UnitRec in candidates:
		if used >= limit:
			break
		if rec == null or rec.stats == null:
			continue
		var tile := arena.grid.get_first_empty_tile()
		if tile.x < 0:
			break
		bench.grid.remove_unit(rec)
		arena.grid.add_unit(tile, rec)
		rec.area = arena
		rec.slide_to(arena.get_global_from_tile(tile), 0.0, 0.0)
		used += 1
		moved += 1

	if moved > 0:
		units_changed.emit()
	return moved


## Debug navigation có bật qua biến môi trường AUTOBATTLER_NAV_DEBUG không.
func _nav_debug_enabled() -> bool:
	var value := OS.get_environment("AUTOBATTLER_NAV_DEBUG").strip_edges().to_lower()
	return value in ["1", "true", "yes", "on"]


# ---------------------------------------------------------------------------
# API sân trái / sân phải (toạ độ local của từng sân)
# ---------------------------------------------------------------------------
## PlayArea của một phe. PLAYER = sân trái, ENEMY = sân phải (null nếu thiếu).
func get_field_area(team: UnitStats.Team) -> PlayArea:
	if team == UnitStats.Team.ENEMY:
		return enemy_area
	return arena


## Kích thước lưới theo số ô (ví dụ Vector2i(8, 14)).
func get_field_size(team: UnitStats.Team) -> Vector2i:
	var area := get_field_area(team)
	if area == null or area.grid == null:
		return Vector2i.ZERO
	return area.grid.size


## Rect thế giới của sân (gốc + kích thước pixel), dùng để kiểm tra một điểm có nằm trong sân hay không.
func get_field_rect(team: UnitStats.Team) -> Rect2:
	var area := get_field_area(team)
	return area.get_area_rect() if area != null else Rect2()


## Tâm một ô theo toạ độ thế giới. Trả Vector2.ZERO nếu ô ngoài sân.
func get_field_position(team: UnitStats.Team, tile: Vector2i) -> Vector2:
	var area := get_field_area(team)
	if area == null or not area.is_tile_in_bounds(tile):
		return Vector2.ZERO
	return area.get_global_from_tile(tile)


## Đổi một điểm thế giới thành ô của sân. Trả PlayArea.NO_TILE nếu ngoài sân.
func get_field_tile(team: UnitStats.Team, world_pos: Vector2) -> Vector2i:
	var area := get_field_area(team)
	if area == null:
		return PlayArea.NO_TILE
	var tile := area.get_tile_from_global(world_pos)
	return tile if area.is_tile_in_bounds(tile) else PlayArea.NO_TILE


# ---------------------------------------------------------------------------
# API lưới chung 16x14 (dùng cho navigation/train AI)
# ---------------------------------------------------------------------------
## Lưới chung 16x14 của trận (tạo lười từ hai sân nếu chưa có).
func get_battle_grid() -> BattleGrid:
	if battle_grid == null and arena != null and enemy_area != null:
		battle_grid = BattleGrid.from_areas(arena, enemy_area)
	return battle_grid


## Kích thước lưới chung theo số ô.
func get_battle_size() -> Vector2i:
	return battle_grid.size if battle_grid != null else Vector2i.ZERO


## Rect thế giới của lưới chung.
func get_battle_rect() -> Rect2:
	if battle_grid == null or not battle_grid.is_valid():
		return Rect2()
	return Rect2(battle_grid.origin,
		Vector2(battle_grid.size) * battle_grid.cell_size)


## Tâm một ô của lưới chung theo toạ độ thế giới.
func get_battle_position(tile: Vector2i) -> Vector2:
	if battle_grid == null or not battle_grid.is_in_bounds(tile):
		return Vector2.ZERO
	return battle_grid.to_world(tile)


## Đổi điểm thế giới thành ô của lưới chung.
func get_battle_tile(world_pos: Vector2) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	var tile := battle_grid.to_tile(world_pos)
	return tile if battle_grid.is_in_bounds(tile) else PlayArea.NO_TILE


## Ô local của một sân -> ô lưới chung.
func get_battle_tile_for(team: UnitStats.Team, local_tile: Vector2i) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	return battle_grid.from_local(team, local_tile)


## Ô lưới chung -> ô local của một sân.
func get_field_tile_from_battle(team: UnitStats.Team, battle_tile: Vector2i) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	return battle_grid.to_local(team, battle_tile)


## Vị trí các unit của một phe. Trong trận lấy từ BattleUnitData; lúc chuẩn bị lấy từ record đang nằm trên sân tương ứng.
func get_unit_positions(team: UnitStats.Team) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _active:
		var list: Array[BattleUnitData] = enemy_units if team == UnitStats.Team.ENEMY else player_units
		for data: BattleUnitData in list:
			out.append(data.pos)
		return out
	var area := get_field_area(team)
	if area != null and area.grid != null:
		for rec: UnitRec in area.grid.get_all_units():
			out.append(rec.pos)
	return out


## Ô của các unit của một phe theo toạ độ local của sân đó.
## Lưu ý: unit đã đi sang sân bên kia thì get_field_tile() trả NO_TILE; dùng get_battle_unit_tiles() nếu cần toạ độ lưới chung.
func get_unit_tiles(team: UnitStats.Team) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _active:
		for data: BattleUnitData in (enemy_units if team == UnitStats.Team.ENEMY else player_units):
			out.append(get_field_tile(team, data.pos))
		return out
	var area := get_field_area(team)
	if area != null and area.grid != null:
		for rec: UnitRec in area.grid.get_all_units():
			out.append(rec.tile)
	return out


## Ô lưới chung của các unit của một phe (ổn định cả khi unit đã đi sang sân kia).
func get_battle_unit_tiles(team: UnitStats.Team) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _active:
		return out
	for data: BattleUnitData in (enemy_units if team == UnitStats.Team.ENEMY else player_units):
		out.append(data.tile)
	return out


## Vị trí các unit của một phe trên lưới chung (alias của get_unit_positions).
func get_battle_unit_positions(team: UnitStats.Team) -> Array[Vector2]:
	return get_unit_positions(team)


## Đường dẫn file log của trận hiện tại/gần nhất ("" nếu log đang tắt).
func get_battle_log_path() -> String:
	return battle_log.path if battle_log != null else ""


# ---------------------------------------------------------------------------
# Vòng đời trận
# ---------------------------------------------------------------------------
## Debug nhanh: B bật/tắt debug và ẩn/hiện UI, Q loại player, E loại enemy.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_B or event.keycode == KEY_B:
			toggle_debug_ui()
			return
	if not _active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_Q:
			remove_team(UnitStats.Team.PLAYER)
		elif event.physical_keycode == KEY_E:
			remove_team(UnitStats.Team.ENEMY)


## Bật/tắt debug navigation và ẩn/hiện toàn bộ UI (shop, item, trait, HUD).
func toggle_debug_ui() -> void:
	if battle_nav_debug != null:
		battle_nav_debug.toggle()
		_apply_debug_ui_state(battle_nav_debug.visible)
	else:
		var hud := get_hud()
		if hud != null:
			hud.visible = not hud.visible


## Đặt trạng thái debug navigation và ẩn/hiện UI.
func set_debug_ui_visible(is_debug: bool) -> void:
	if battle_nav_debug != null:
		battle_nav_debug.set_debug_visible(is_debug)
	_apply_debug_ui_state(is_debug)


## Kiểm tra chế độ debug navigation + ẩn UI có đang bật không.
func is_debug_ui_active() -> bool:
	return battle_nav_debug != null and battle_nav_debug.visible


## Lấy CanvasLayer HUD của arena.
func get_hud() -> CanvasLayer:
	if arena != null:
		var curr: Node = arena
		while curr != null:
			var h := curr.get_node_or_null("HUD") as CanvasLayer
			if h != null:
				return h
			curr = curr.get_parent()
	if is_inside_tree():
		return get_tree().root.find_child("HUD", true, false) as CanvasLayer
	return null


## Ẩn/hiện toàn bộ UI con của HUD theo trạng thái debug.
func _apply_debug_ui_state(is_debug: bool) -> void:
	var hud := get_hud()
	if hud != null:
		hud.visible = not is_debug
		for child_name in ["Shop", "ItemShopUI", "Traits"]:
			var c := hud.get_node_or_null(child_name) as CanvasItem
			if c != null:
				c.visible = not is_debug
	else:
		_set_ui_node_visible("Shop", not is_debug)
		_set_ui_node_visible("ItemShopUI", not is_debug)
		_set_ui_node_visible("Traits", not is_debug)
	if is_debug:
		var tooltip_handler := get_node_or_null("/root/TooltipHandler")
		if tooltip_handler != null and tooltip_handler.has_method("hide_all"):
			tooltip_handler.hide_all()


## Đặt hiện/ẩn một node UI con của HUD theo tên.
func _set_ui_node_visible(node_name: String, is_vis: bool) -> void:
	if not is_inside_tree():
		return
	var target_node := get_tree().root.find_child(node_name, true, false) as CanvasItem
	if target_node != null:
		target_node.visible = is_vis


var _last_phase: GameState.Phase = GameState.Phase.PREPARATION


## GameState đổi: chuyển phase thì bắt đầu trận hoặc dọn dẹp kết thúc trận.
func _on_game_state_changed() -> void:
	if game_state == null:
		return
	if game_state.current_phase == _last_phase:
		return
	_last_phase = game_state.current_phase
	if game_state.current_phase == GameState.Phase.BATTLE:
		_prepare_fight()
	else:
		_clean_up_fight()


## Đang trong trận: tick sim, ghi log, phát âm và thu thập unit chết.
func _process(delta: float) -> void:
	if not _active or battle_sim == null:
		return
	battle_sim.tick(delta)
	var actions := battle_sim.consume_actions()
	_play_attack_sfx(actions)
	var deaths := _collect_dead_units(actions)
	# Trận vừa kết thúc trong _collect_dead_units -> _clean_up_fight đã dọn dẹp.
	if not _active:
		return
	if battle_field != null:
		battle_field.set_projectiles(battle_sim.projectiles)
		battle_field.set_ability_fx(battle_sim.ability_fx)
		battle_field.sync_positions()
	# Khi có unit chết, action của tick này đã được ghi (force) trong _collect_dead_units, không ghi lại để khỏi trùng.
	if battle_log != null and deaths == 0:
		battle_log.record_tick(battle_sim.time, _all_units(), actions)


## Âm mỗi đòn đánh (gồm cả đánh xa): ưu tiên UnitStats.attack_sound của unit đó, không có thì cận chiến dùng `attack_sound` (slash) còn đánh xa im lặng.
## Action "cast" phát UnitStats.ability.sound. Nhiều unit đánh cùng tick -> nhiều tiếng; pool SFXPlayer tự lo (bỏ qua khi hết player rảnh, không cắt tiếng đang phát).
func _play_attack_sfx(actions: Array[Dictionary]) -> void:
	for action: Dictionary in actions:
		var kind := String(action.get("type", ""))
		if kind != "attack" and kind != "cast":
			continue
		var data := _find_unit(int(action.get("unit", -1)))
		var sound: AudioStream = null
		if data != null and data.stats != null:
			if kind == "cast":
				if data.stats.ability != null:
					sound = data.stats.ability.sound
			elif data.stats.attack_sound != null:
				sound = data.stats.attack_sound
		if sound == null and kind == "attack" \
				and int(action.get("range", 1)) <= 1:
			sound = attack_sound
		if sound != null:
			SFXPlayer.play(sound)


## Tìm BattleUnitData đang sống theo id (để lấy âm đánh riêng của unit).
func _find_unit(unit_id: int) -> BattleUnitData:
	if unit_id < 0:
		return null
	for data: BattleUnitData in player_units:
		if data != null and data.id == unit_id:
			return data
	for data: BattleUnitData in enemy_units:
		if data != null and data.id == unit_id:
			return data
	return null


## Gỡ các unit HP về 0 khỏi trận (thay queue_free). Trả về số unit bị gỡ. Gỡ ngay trong tick để unit chết không còn chiếm ô/đánh tiếp.
func _collect_dead_units(actions: Array[Dictionary]) -> int:
	if not _active:
		return 0
	var removed := _remove_dead(player_units)
	removed += _remove_dead(enemy_units)
	if removed == 0:
		return 0
	if battle_sim != null:
		battle_sim.prune_dead()
	if battle_field != null:
		battle_field.set_units(_all_units())
	if battle_log != null and battle_sim != null:
		# force = true: ghi ngay action hurt/death của tick vừa rồi.
		battle_log.record_tick(battle_sim.time, _all_units(), actions, true)
	units_changed.emit()
	_check_end()
	return removed


## Gỡ mọi unit đã chết khỏi một danh sách; trả về số đã gỡ.
static func _remove_dead(list: Array[BattleUnitData]) -> int:
	var removed := 0
	for i in range(list.size() - 1, -1, -1):
		var data := list[i]
		if data != null and data.is_dead():
			list.remove_at(i)
			removed += 1
	return removed


## Chuẩn bị trận: kéo unit từ bench đầy arena, copy roster, gắn trang bị/trait rồi vào trận.
func _prepare_fight() -> void:
	# Nếu arena chưa đầy giới hạn thì kéo thêm từ bench. Làm trước khi copy roster để các unit này vào trận và được trả lại arena sau trận.
	fill_arena_from_bench()
	var players := BattleRoster.build(arena)
	if players.is_empty():
		# Chưa có thông báo UI; chỉ debug theo yêu cầu.
		print("BattleHandler: khong co unit nao o arena de vao tran.")
		game_state.current_phase = GameState.Phase.PREPARATION
		return

	# Copy xong mới tạm gỡ arena khỏi lưới: field/combiner không còn thấy các record này, nên mua/gộp unit trên bench không dính vào quân đang đánh.
	# Bật _active trước khi detach: HUD sẽ đọc player_units thay vì thấy arena vừa trống và hiện 0.
	player_units = players
	_active = true
	if game_state != null:
		game_state.last_battle_result = GameState.BattleResult.NONE
	_arena_snapshot = arena.detach_units()
	if enemy_area != null:
		enemy_units = BattleRoster.build_enemy_team(enemy_area, DEFAULT_ENEMY_LOADOUT)
	else:
		# Không fallback về sân trái: thiếu sân phải thì không đặt enemy.
		push_warning("BattleHandler: thieu EnemyPlayArea -> tran khong co enemy.")
		enemy_units.clear()

	battle_grid = BattleGrid.from_areas(arena, enemy_area)
	_assign_battle_tiles()
	_apply_loadout(players)
	_apply_loadout(enemy_units)
	if battle_field != null:
		battle_field.set_units(_all_units())
		battle_field.visible = true

	battle_sim = BattleSim.new()
	battle_sim.setup(battle_grid, _all_units())
	battle_sim.trigger_battle_start_items()
	battle_nav = battle_sim.nav
	_start_battle_log()
	units_changed.emit()


## Gán ô lưới chung cho mọi unit trong trận theo vị trí sân của chúng.
func _assign_battle_tiles() -> void:
	if battle_grid == null or not battle_grid.is_valid():
		return
	for data: BattleUnitData in _all_units():
		var tile := battle_grid.to_tile(data.pos)
		if not battle_grid.is_in_bounds(tile):
			tile = Vector2i.ZERO
		data.tile = tile
		data.home_tile = tile


## Gắn trang bị + trait bonus cho unit player trước khi sim chạy. Chỉ sửa BattleUnitData (bản sao trong trận), không đụng UnitStats/UnitRec.
func _apply_loadout(players: Array[BattleUnitData]) -> void:
	# 1) Item trước: mở rộng AD/AP/HP… theo từng món.
	for data: BattleUnitData in players:
		if data != null:
			data.apply_item_loadout()

	# 2) Trait bonus: đếm tên khác nhau trong đội hình, lấy mốc cao nhất.
	var traits := Trait.get_unique_traits_for_battle_units(players)
	for trait_data: Trait in traits:
		var unit_count := trait_data.get_unique_unit_count_for_battle_units(players)
		if not trait_data.is_active(unit_count):
			continue
		var bonus := trait_data.get_active_bonus(unit_count)
		if bonus == null:
			continue
		for data: BattleUnitData in players:
			if data == null or data.stats == null:
				continue
			if Trait.get_traits_for_unit(data.stats).has(trait_data):
				bonus.apply(data)

	# 3) Áp modifier vào HP/mana tối đa (lúc này HP đang đầy).
	for data: BattleUnitData in players:
		if data != null:
			data.refresh_max_stats()
			data.apply_starting_mana()


## Public cho test/debug: gắn item + trait vào danh sách đã build.
func apply_loadout(players: Array[BattleUnitData]) -> void:
	_apply_loadout(players)


## BattleUnitData đang sống ứng với một UnitRec (null nếu không có/chưa vào trận).
func find_live_unit(rec: UnitRec) -> BattleUnitData:
	if rec == null:
		return null
	for data: BattleUnitData in player_units:
		if data != null and data.source_rec == rec and not data.is_dead():
			return data
	return null


## Đổi trang bị của một UnitRec trong lúc trận: đồng bộ `items` sang BattleUnitData tương ứng rồi áp lại modifier.
## Nhờ vậy kéo item lên unit đang đánh vẫn ăn ngay. Gọi sau khi sửa xong UnitRec (mặc/tháo/ghép item).
func refresh_unit_items(rec: UnitRec) -> void:
	var data := find_live_unit(rec)
	if data == null:
		return
	data.items.assign(rec.get_items())
	data.apply_item_loadout()


## Mở file log trận mới nếu cấu hình bật log.
func _start_battle_log() -> void:
	battle_log = BattleLog.new(BattleLog.logging_enabled())
	if not battle_log.enabled:
		return
	var battle_id := "%d_%d" % [
		int(Time.get_unix_time_from_system()), Time.get_ticks_msec()]
	battle_log.begin(battle_id, battle_grid, _all_units())


## Kết thúc trận: đóng log, trả unit về lưới, hiện lại arena và phát kết quả.
func _clean_up_fight() -> void:
	if _active and battle_sim != null and battle_log != null and battle_log.is_open():
		battle_log.end("aborted", battle_sim.time, _all_units())
	_active = false
	battle_sim = null
	battle_nav = null
	player_units.clear()
	enemy_units.clear()
	if battle_field != null:
		battle_field.clear()
	if arena != null and not _arena_snapshot.is_empty():
		arena.restore_units(_arena_snapshot)
		_arena_snapshot.clear()
	units_changed.emit()


## Toàn bộ unit đang sống của cả hai phe trong trận.
func _all_units() -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	out.append_array(player_units)
	out.append_array(enemy_units)
	return out


## Gỡ toàn bộ một phe khỏi trận (debug / sau này là khi HP về 0).
func remove_team(team: UnitStats.Team) -> void:
	if not _active:
		return
	if team == UnitStats.Team.PLAYER:
		player_units.clear()
	else:
		enemy_units.clear()
	if battle_field != null:
		battle_field.set_units(_all_units())
	if battle_sim != null:
		battle_sim.set_units(_all_units())
	if battle_log != null:
		battle_log.record_tick(
			battle_sim.time if battle_sim != null else 0.0,
			_all_units(), [], true)
	units_changed.emit()
	_check_end()


## Kiểm tra một phe đã hết unit sống chưa để kết thúc trận.
func _check_end() -> void:
	if not _active:
		return
	if player_units.is_empty():
		_finish(false)
	elif enemy_units.is_empty():
		_finish(true)


## Kết thúc trận: ghi kết quả vào GameState, phát battle_resolved và dọn dẹp.
func _finish(player_is_winner: bool) -> void:
	var result := GameState.BattleResult.VICTORY if player_is_winner else GameState.BattleResult.DEFEAT
	var p_survivors := player_units.size()
	var e_survivors := enemy_units.size()
	var battle_time := battle_sim.time if battle_sim != null else 0.0

	if battle_log != null and battle_log.is_open():
		battle_log.end("player" if player_is_winner else "enemy", battle_time, _all_units())

	if game_state != null:
		if game_state.current_phase == GameState.Phase.BATTLE:
			game_state.current_phase = GameState.Phase.PREPARATION
		game_state.last_battle_result = result
		game_state.battle_count += 1
		if player_is_winner:
			game_state.streak = (game_state.streak + 1) if game_state.streak > 0 else 1
		else:
			game_state.streak = (game_state.streak - 1) if game_state.streak < 0 else -1

	var summary := {
		"result": result,
		"is_winner": player_is_winner,
		"winner_name": "PLAYER" if player_is_winner else "ENEMY",
		"player_survivors": p_survivors,
		"enemy_survivors": e_survivors,
		"duration": battle_time,
		"streak": game_state.streak if game_state != null else 0,
		"battle_count": game_state.battle_count if game_state != null else 1,
	}

	battle_resolved.emit(result, summary)
	if player_is_winner:
		player_won.emit()
	else:
		enemy_won.emit()
