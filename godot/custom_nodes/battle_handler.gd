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
## duoi la API chung de lay kich thuoc / rect / vi tri o cho giai doan sau.
##
## Pham vi ep3: chi dung tran (hien quan + 5 enemy test), chua co di chuyen /
## tan cong / HP that. Cac buoc sau chi can sua BattleField/BattleUnitData.

const ZOMBIE := preload("res://data/enemies/zombie.tres")
## 5 o enemy test, tinh theo luoi LOCAL cua EnemyPlayArea (8x14).
## Dao trai/phai so voi doi hinh cu de enemy dung o nua san ben phai.
const ENEMY_TILES: Array[Vector2i] = [
	Vector2i(1, 1),
	Vector2i(0, 2),
	Vector2i(1, 3),
	Vector2i(0, 4),
	Vector2i(1, 5),
]

signal player_won
signal enemy_won

@export var game_state: GameState
## San trai cua nguoi choi.
@export var arena: PlayArea
## San phai cua enemy. De trong thi handler thu tim Fields/EnemyPlayArea.
@export var enemy_area: PlayArea

var battle_field: BattleField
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


## So unit se vao tran (chi tinh arena).
func player_count() -> int:
	return BattleRoster.count(arena)


# ---------------------------------------------------------------------------
# API san trai / san phai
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


## O cua cac unit cua 1 phe (cung quy uoc voi get_unit_positions).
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


## Debug nhanh giong ep3: Q loai player, E loai enemy.
func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_Q:
			remove_team(UnitStats.Team.PLAYER)
		elif event.physical_keycode == KEY_E:
			remove_team(UnitStats.Team.ENEMY)


func _on_game_state_changed() -> void:
	if game_state == null:
		return
	if game_state.current_phase == GameState.Phase.BATTLE:
		_prepare_fight()
	else:
		_clean_up_fight()


func _prepare_fight() -> void:
	var players := BattleRoster.build(arena)
	if players.is_empty():
		# Chua co thong bao UI; chi debug theo yeu cau.
		print("BattleHandler: khong co unit nao o arena de vao tran.")
		game_state.current_phase = GameState.Phase.PREPARATION
		return

	# Copy xong moi tam go arena khoi luoi: field/combiner khong con thay cac
	# record nay, nen mua / gop unit tren bench khong dinh vao quan dang danh.
	_arena_snapshot = arena.detach_units()
	player_units = players
	if enemy_area != null:
		enemy_units = BattleRoster.build_enemy(ZOMBIE, enemy_area, ENEMY_TILES)
	else:
		# Khong fallback ve san trai: thieu san phai thi khong dat enemy.
		push_warning("BattleHandler: thieu EnemyPlayArea -> tran khong co enemy.")
		enemy_units.clear()
	_active = true
	if battle_field != null:
		battle_field.set_units(_all_units())
		battle_field.visible = true


func _clean_up_fight() -> void:
	_active = false
	player_units.clear()
	enemy_units.clear()
	if battle_field != null:
		battle_field.clear()
	if arena != null and not _arena_snapshot.is_empty():
		arena.restore_units(_arena_snapshot)
		_arena_snapshot.clear()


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
	_check_end()


func _check_end() -> void:
	if not _active:
		return
	if player_units.is_empty():
		_finish(false)
	elif enemy_units.is_empty():
		_finish(true)


func _finish(player_is_winner: bool) -> void:
	if game_state != null and game_state.current_phase == GameState.Phase.BATTLE:
		game_state.current_phase = GameState.Phase.PREPARATION
	if player_is_winner:
		player_won.emit()
	else:
		enemy_won.emit()
