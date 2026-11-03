class_name BattleHandler
extends Node
## Dieu phoi 1 tran o muc DU LIEU: gom unit ARENA, tao danh sach BattleUnitData,
## tam go arena khoi luoi va hien BattleField. Bench la vung rieng, van hien va
## tuong tac binh thuong trong tran. KHONG tao node cho tung unit.
##
## Hai san rieng:
##   - arena      = san TRAI, 8x14, unit cua nguoi choi.
##   - enemy_area = san PHAI, 8x14, chi de lay vi tri cho enemy test.
## Enemy KHONG BAO GIO dat vao arena cua nguoi choi. Cac ham get_field_* ben
## duoi la API chung de lay kich thuoc / rect / vi tri o.
##
## Truoc khi vao tran, arena duoc keo day tu bench toi gioi han level (neu con
## cho). Cac unit da keo se duoc tra lai arena sau tran nhu unit arena binh thuong.
##
## Ep4 (data-only):
##   - BattleGrid ghep 2 san thanh luoi chung 16x14 (player x 0..7, enemy x 8..15).
##   - BattleNavigation BFS + slot/claim tren luoi chung, occupancy lay tu BattleUnitData.
##   - BattleSim tick chon target / tim duong / di chuyen, chua tru HP.
##   - BattleLog la sidecar JSONL, mac dinh TAT, dung de train AI sau nay.
##
## Ep5 (data-only):
##   - Thay FiniteStateMachine / State / UnitAI node bang field `state` tren
##     BattleUnitData: IDLE / CHASE / STUCK / AUTO_ATTACK. Moi lan doi state ghi
##     action "state".
##   - AUTO_ATTACK la placeholder: dem + log action "attack", chua tru HP.
##
## Ep6 (data-only):
##   - UnitStats co bo chi so tran (max_health/mana/attack_damage/attack_speed/
##     attack_range/...); HP/mana cua unit lay theo tier khi vao tran (thay
##     reset_health/reset_mana cua khoa hoc).
##   - DetectRange -> attack_range (so o) trong BattleSim; TargetFinder -> chon
##     target gan nhat theo BFS / trong tam danh.
##   - attack_speed -> nhip danh, attack_damage -> action "attack".
##   - HitBox/HurtBox -> BattleUnitData.take_damage() + BattleSim.apply_damage()
##     ghi action "hurt"/"death". Don danh CHUA goi apply_damage (ep7 moi noi),
##     nen HP chua bi tru trong tran.
##   - Thanh HP/mana tren unit (BattleField) doc truc tiep tu BattleUnitData.
##
## Ep7 (danh that, data-only):
##   - Don danh tru HP that (BattleSim._resolve_attack_hit -> apply_damage).
##   - HP ve 0 -> dead; _collect_dead_units() go unit khoi tran ngay sau tick
##     (thay queue_free cua khoa hoc), cap nhat BattleField/BattleSim/BattleLog
##     va ket thuc tran khi 1 phe het unit song.
##   - Vet chan melee ve bang MultiMesh (BattleField), khong spawn effect scene.
##   - Am danh melee: SFXPlayer.play(AudioCues.SLASH) dung luc don bat dau (khop
##     vet chan). Danh xa chua co tieng rieng (khoa hoc con TODO projectile).
##
## Ep8 (dan xa, data-only):
##   - Danh xa ban BattleProjectile (BattleSim.projectiles), sat thuong + mana chi
##     tinh khi dan toi noi (thay Projectile + HitBox cua khoa hoc).
##   - Moi frame truyen dan sang BattleField de ve MultiMesh (1 lop / texture),
##     khong tao Node2D / Area2D cho vien dan.
##   - Am moi don: UnitStats.attack_sound neu co; khong thi melee dung SLASH con
##     danh xa im lang (chua co tieng ban rieng).
##
## Ep9 (ky nang chu dong, data-only):
##   - Mana day -> BattleSim cho unit vao State.CAST, chay BattleAbility cua
##     UnitStats (thay CastState + UnitAbility scene cua khoa hoc): cung ten,
##     dan xuyen thau, hoac chem 3 o + day lui.
##   - Hieu ung van ve bang MultiMesh: dan dung lop ep8, vet chem la lop
##     BattleAbilityFx (BattleField.set_ability_fx), khong spawn Node2D/Area2D.
##   - Action "cast" phat UnitStats.ability.sound; "ability"/"ability_hit"/
##     "knockback" duoc ghi ra battle log.

const ZOMBIE := preload("res://data/enemies/zombie.tres")
## 5 o enemy test, tinh theo luoi LOCAL cua EnemyPlayArea (8x14).
## Dao trai/phai so voi doi hinh cu de enemy dung o nua san ben phai.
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

## Doi hinh enemy mac dinh: cac unit thuc thu kem trang bi tuong ung (phe khac).
const DEFAULT_ENEMY_LOADOUT: Array[Dictionary] = [
	{
		"unit": "res://data/units/bear.tres",
		"tile": Vector2i(1, 1),
		"items": ["res://data/items/fire_shield.tres", "res://data/items/plate_boot.tres"],
	},
	{
		"unit": "res://data/units/knight.tres",
		"tile": Vector2i(0, 2),
		"items": ["res://data/items/sword.tres", "res://data/items/gold_visored_helm.tres"],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(1, 3),
		"items": ["res://data/items/fire_shield.tres", "res://data/items/belt.tres"],
	},
	{
		"unit": "res://data/units/ninja.tres",
		"tile": Vector2i(0, 4),
		"items": ["res://data/items/crossed_blades.tres", "res://data/items/hastened_foot.tres"],
	},
	{
		"unit": "res://data/units/demon.tres",
		"tile": Vector2i(1, 5),
		"items": ["res://data/items/blessed_ring.tres", "res://data/items/gem.tres"],
	},
	{
		"unit": "res://data/units/bear.tres",
		"tile": Vector2i(0, 6),
		"items": ["res://data/items/belt.tres", "res://data/items/plate_boot.tres"],
	},
	{
		"unit": "res://data/units/knight.tres",
		"tile": Vector2i(1, 7),
		"items": ["res://data/items/sword.tres", "res://data/items/amulet.tres"],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 8),
		"items": ["res://data/items/gold_visored_helm.tres", "res://data/items/sword.tres"],
	},
	{
		"unit": "res://data/units/ninja.tres",
		"tile": Vector2i(1, 9),
		"items": ["res://data/items/hastened_foot.tres", "res://data/items/sword.tres"],
	},
	{
		"unit": "res://data/units/demon.tres",
		"tile": Vector2i(0, 10),
		"items": ["res://data/items/ring.tres", "res://data/items/crown_scepter.tres"],
	},
	{
		"unit": "res://data/units/knight.tres",
		"tile": Vector2i(1, 11),
		"items": ["res://data/items/plate_boot.tres"],
	},
	{
		"unit": "res://data/units/hero.tres",
		"tile": Vector2i(0, 12),
		"items": ["res://data/items/frost_ward.tres"],
	},
]

signal player_won
signal enemy_won
## Phat khi tran dau ket thuc voi ket qua va tom tat so lieu (dung cho UI ket qua va he thong game).
signal battle_resolved(result: GameState.BattleResult, summary: Dictionary)
## So unit cua doi hinh thay doi (vao tran / unit chet / ket thuc tran).
signal units_changed

## So unit toi da khi khong tim thay PlayerStats (level 9 = 9 unit).
const DEFAULT_MAX_TEAM_SIZE := 9

@export var game_state: GameState
## San trai cua nguoi choi.
@export var arena: PlayArea
## San phai cua enemy. De trong thi handler thu tim Fields/EnemyPlayArea.
@export var enemy_area: PlayArea
## Bench de tu dong keo unit vao arena truoc tran.
@export var bench_area: PlayArea
## Gioi han unit = level hien tai cua nguoi choi.
@export var player_stats: PlayerStats
## Am don danh MELEE mac dinh (ep7). Gan AudioCues.SLASH; de trong = khong phat
## tieng. Tu ep8, unit nao co UnitStats.attack_sound rieng thi dung am do.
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
## Snapshot record arena da tam go khoi luoi luc vao tran.
var _arena_snapshot: Array[Dictionary] = []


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


## So unit cua doi hinh. Luc chuan bi tinh theo arena; trong tran lay tu
## player_units vi arena da bi tam go khoi luoi (tranh HUD hien 0).
func player_count() -> int:
	if _active:
		return player_units.size()
	return BattleRoster.count(arena)


## Gioi han unit theo level hien tai (level 9 = 9 unit).
func max_team_size() -> int:
	if player_stats != null:
		return maxi(player_stats.level, 1)
	return DEFAULT_MAX_TEAM_SIZE


## Keo unit tu bench vao arena toi khi du gioi han hoac bench het unit.
## Tra ve so unit da chuyen. Dung truoc khi copy roster vao tran.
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
	# Uu tien trai sang phai / tren xuong duoi cho on dinh, de test va AI de doc.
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


func _nav_debug_enabled() -> bool:
	var value := OS.get_environment("AUTOBATTLER_NAV_DEBUG").strip_edges().to_lower()
	return value in ["1", "true", "yes", "on"]


# ---------------------------------------------------------------------------
# API san trai / san phai (toa do LOCAL cua tung san)
# ---------------------------------------------------------------------------
## PlayArea cua 1 phe. PLAYER = san trai, ENEMY = san phai (null neu thieu).
func get_field_area(team: UnitStats.Team) -> PlayArea:
	if team == UnitStats.Team.ENEMY:
		return enemy_area
	return arena


## Kich thuoc luoi theo SO O (vd Vector2i(8, 14)).
func get_field_size(team: UnitStats.Team) -> Vector2i:
	var area := get_field_area(team)
	if area == null or area.grid == null:
		return Vector2i.ZERO
	return area.grid.size


## Rect the gioi cua san (goc + kich thuoc pixel), dung de kiem tra 1 diem
## co nam trong san hay khong.
func get_field_rect(team: UnitStats.Team) -> Rect2:
	var area := get_field_area(team)
	return area.get_area_rect() if area != null else Rect2()


## Tam 1 o theo toa do the gioi. Tra Vector2.ZERO neu o ngoai san.
func get_field_position(team: UnitStats.Team, tile: Vector2i) -> Vector2:
	var area := get_field_area(team)
	if area == null or not area.is_tile_in_bounds(tile):
		return Vector2.ZERO
	return area.get_global_from_tile(tile)


## Doi 1 diem the gioi thanh o cua san. Tra PlayArea.NO_TILE neu ngoai san.
func get_field_tile(team: UnitStats.Team, world_pos: Vector2) -> Vector2i:
	var area := get_field_area(team)
	if area == null:
		return PlayArea.NO_TILE
	var tile := area.get_tile_from_global(world_pos)
	return tile if area.is_tile_in_bounds(tile) else PlayArea.NO_TILE


# ---------------------------------------------------------------------------
# API luoi CHUNG 16x14 (dung cho navigation / train AI)
# ---------------------------------------------------------------------------
func get_battle_grid() -> BattleGrid:
	if battle_grid == null and arena != null and enemy_area != null:
		battle_grid = BattleGrid.from_areas(arena, enemy_area)
	return battle_grid


func get_battle_size() -> Vector2i:
	return battle_grid.size if battle_grid != null else Vector2i.ZERO


func get_battle_rect() -> Rect2:
	if battle_grid == null or not battle_grid.is_valid():
		return Rect2()
	return Rect2(battle_grid.origin,
		Vector2(battle_grid.size) * battle_grid.cell_size)


func get_battle_position(tile: Vector2i) -> Vector2:
	if battle_grid == null or not battle_grid.is_in_bounds(tile):
		return Vector2.ZERO
	return battle_grid.to_world(tile)


func get_battle_tile(world_pos: Vector2) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	var tile := battle_grid.to_tile(world_pos)
	return tile if battle_grid.is_in_bounds(tile) else PlayArea.NO_TILE


## O local cua 1 san -> o luoi chung.
func get_battle_tile_for(team: UnitStats.Team, local_tile: Vector2i) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	return battle_grid.from_local(team, local_tile)


## O luoi chung -> o local cua 1 san.
func get_field_tile_from_battle(team: UnitStats.Team, battle_tile: Vector2i) -> Vector2i:
	if battle_grid == null:
		return PlayArea.NO_TILE
	return battle_grid.to_local(team, battle_tile)


## Vi tri cac unit cua 1 phe. Trong tran lay tu BattleUnitData; luc chuan bi
## lay tu record dang nam tren san tuong ung.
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


## O cua cac unit cua 1 phe theo toa do LOCAL cua san do.
## Luu y: unit da di sang san ben kia thi get_field_tile() tra NO_TILE; dung
## get_battle_unit_tiles() neu can toa do luoi chung.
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


## O luoi CHUNG cua cac unit cua 1 phe (on dinh ca khi unit da di sang san kia).
func get_battle_unit_tiles(team: UnitStats.Team) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _active:
		return out
	for data: BattleUnitData in (enemy_units if team == UnitStats.Team.ENEMY else player_units):
		out.append(data.tile)
	return out


func get_battle_unit_positions(team: UnitStats.Team) -> Array[Vector2]:
	return get_unit_positions(team)


## Duong dan file log cua tran hien tai / gan nhat ("" neu log dang tat).
func get_battle_log_path() -> String:
	return battle_log.path if battle_log != null else ""


# ---------------------------------------------------------------------------
# Vong doi tran
# ---------------------------------------------------------------------------
## Debug nhanh: B bat/tat debug va an/hien UI, Q loai player, E loai enemy.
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


## Bat / tat debug navigation va an / hien toan bo UI (shop, item, trait, HUD).
func toggle_debug_ui() -> void:
	if battle_nav_debug != null:
		battle_nav_debug.toggle()
		_apply_debug_ui_state(battle_nav_debug.visible)
	else:
		var hud := get_hud()
		if hud != null:
			hud.visible = not hud.visible


## Dat trang thai debug navigation va an / hien UI.
func set_debug_ui_visible(is_debug: bool) -> void:
	if battle_nav_debug != null:
		battle_nav_debug.set_debug_visible(is_debug)
	_apply_debug_ui_state(is_debug)


## Kiem tra che do debug navigation + an UI co dang bat khong.
func is_debug_ui_active() -> bool:
	return battle_nav_debug != null and battle_nav_debug.visible


## Lay CanvasLayer HUD cua arena.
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


func _set_ui_node_visible(node_name: String, is_vis: bool) -> void:
	if not is_inside_tree():
		return
	var target_node := get_tree().root.find_child(node_name, true, false) as CanvasItem
	if target_node != null:
		target_node.visible = is_vis


var _last_phase: GameState.Phase = GameState.Phase.PREPARATION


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


func _process(delta: float) -> void:
	if not _active or battle_sim == null:
		return
	battle_sim.tick(delta)
	var actions := battle_sim.consume_actions()
	_play_attack_sfx(actions)
	var deaths := _collect_dead_units(actions)
	# Tran vua ket thuc trong _collect_dead_units -> _clean_up_fight da don dep.
	if not _active:
		return
	if battle_field != null:
		battle_field.set_projectiles(battle_sim.projectiles)
		battle_field.set_ability_fx(battle_sim.ability_fx)
		battle_field.sync_positions()
	# Khi co unit chet, action cua tick nay da duoc ghi (force) trong
	# _collect_dead_units, khong ghi lai de khoi trung.
	if battle_log != null and deaths == 0:
		battle_log.record_tick(battle_sim.time, _all_units(), actions)


## Am moi don danh (ep8: `auto_attack_sound` cua khoa hoc, gom ca danh xa).
## Action "attack" mang "unit" + "range": uu tien UnitStats.attack_sound cua
## unit do, khong co thi melee dung `attack_sound` (slash) con danh xa im lang.
## Ep9: action "cast" phat UnitStats.ability.sound (UnitAbility.sound cua khoa hoc).
## Nhieu unit danh cung tick -> nhieu tieng; pool SFXPlayer tu lo (bo qua khi het
## player ranh, khong cat tieng dang phat).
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


## Tim BattleUnitData dang song theo id (de lay am danh rieng cua unit).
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


## Ep7: go cac unit HP ve 0 khoi tran (thay queue_free cua khoa hoc). Tra ve so
## unit bi go. Go ngay trong tick de unit chet khong con chiem o / danh tiep.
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
		# force = true: ghi ngay action hurt/death cua tick vua roi.
		battle_log.record_tick(battle_sim.time, _all_units(), actions, true)
	units_changed.emit()
	_check_end()
	return removed


static func _remove_dead(list: Array[BattleUnitData]) -> int:
	var removed := 0
	for i in range(list.size() - 1, -1, -1):
		var data := list[i]
		if data != null and data.is_dead():
			list.remove_at(i)
			removed += 1
	return removed


func _prepare_fight() -> void:
	# Neu arena chua day gioi han thi keo them tu bench. Lam TRUOC khi copy
	# roster de cac unit nay vao tran va duoc tra lai arena sau tran.
	fill_arena_from_bench()
	var players := BattleRoster.build(arena)
	if players.is_empty():
		# Chua co thong bao UI; chi debug theo yeu cau.
		print("BattleHandler: khong co unit nao o arena de vao tran.")
		game_state.current_phase = GameState.Phase.PREPARATION
		return

	# Copy xong moi tam go arena khoi luoi: field/combiner khong con thay cac
	# record nay, nen mua / gop unit tren bench khong dinh vao quan dang danh.
	# Bat _active TRUOC khi detach: HUD se doc player_units thay vi thay arena
	# vua trong va hien 0.
	player_units = players
	_active = true
	if game_state != null:
		game_state.last_battle_result = GameState.BattleResult.NONE
	_arena_snapshot = arena.detach_units()
	if enemy_area != null:
		enemy_units = BattleRoster.build_enemy_team(enemy_area, DEFAULT_ENEMY_LOADOUT)
	else:
		# Khong fallback ve san trai: thieu san phai thi khong dat enemy.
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


func _assign_battle_tiles() -> void:
	if battle_grid == null or not battle_grid.is_valid():
		return
	for data: BattleUnitData in _all_units():
		var tile := battle_grid.to_tile(data.pos)
		if not battle_grid.is_in_bounds(tile):
			tile = Vector2i.ZERO
		data.tile = tile
		data.home_tile = tile


## Ep12/13: gan trang bi + trait bonus cho unit player TRUOC khi sim chay.
## Chi sua BattleUnitData (ban sao trong tran), khong dung UnitStats / UnitRec.
func _apply_loadout(players: Array[BattleUnitData]) -> void:
	# 1) Item truoc: mo rong AD/AP/HP... theo tung mon.
	for data: BattleUnitData in players:
		if data != null:
			data.apply_item_loadout()

	# 2) Trait bonus: dem ten KHAC NHAU trong doi hinh, lay moc cao nhat.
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

	# 3) Ap modifier vao HP/mana toi da (luc nay HP dang day).
	for data: BattleUnitData in players:
		if data != null:
			data.refresh_max_stats()
			data.apply_starting_mana()


## Public cho test / debug: gan item + trait vao danh sach da build.
func apply_loadout(players: Array[BattleUnitData]) -> void:
	_apply_loadout(players)


## BattleUnitData dang song ung voi 1 UnitRec (null neu khong co / chua vao tran).
func find_live_unit(rec: UnitRec) -> BattleUnitData:
	if rec == null:
		return null
	for data: BattleUnitData in player_units:
		if data != null and data.source_rec == rec and not data.is_dead():
			return data
	return null


## Doi trang bi cua 1 UnitRec trong luc tran: dong bo `items` sang BattleUnitData
## tuong ung roi ap lai modifier. Nho vay keo item len unit dang danh van an ngay.
## Goi sau khi sua xong UnitRec (mac / thao / ghep item).
func refresh_unit_items(rec: UnitRec) -> void:
	var data := find_live_unit(rec)
	if data == null:
		return
	data.items.assign(rec.get_items())
	data.apply_item_loadout()


func _start_battle_log() -> void:
	battle_log = BattleLog.new(BattleLog.logging_enabled())
	if not battle_log.enabled:
		return
	var battle_id := "%d_%d" % [
		int(Time.get_unix_time_from_system()), Time.get_ticks_msec()]
	battle_log.begin(battle_id, battle_grid, _all_units())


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


func _all_units() -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	out.append_array(player_units)
	out.append_array(enemy_units)
	return out


## Go toan bo 1 phe khoi tran (debug / sau nay la khi HP ve 0).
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


func _check_end() -> void:
	if not _active:
		return
	if player_units.is_empty():
		_finish(false)
	elif enemy_units.is_empty():
		_finish(true)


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
