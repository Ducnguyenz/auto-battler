class_name BattleHandler
extends Node
## Dieu phoi 1 tran o muc DU LIEU: gom unit ARENA, tao danh sach BattleUnitData,
## tam go arena khoi luoi va hien BattleField. Bench la vung rieng, van hien va
## tuong tac binh thuong trong tran. KHONG tao node cho tung unit.
##
## Pham vi ep3: chi dung tran (hien quan + 5 enemy test), chua co di chuyen /
## tan cong / HP that. Cac buoc sau chi can sua BattleField/BattleUnitData.

const ZOMBIE := preload("res://data/enemies/zombie.tres")
## 5 o enemy test, nam phia tren/ben phai arena (8x14).
const ENEMY_TILES: Array[Vector2i] = [
	Vector2i(6, 1),
	Vector2i(7, 2),
	Vector2i(6, 3),
	Vector2i(7, 4),
	Vector2i(6, 5),
]

signal player_won
signal enemy_won

@export var game_state: GameState
@export var arena: PlayArea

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
	if game_state != null and not game_state.changed.is_connected(_on_game_state_changed):
		game_state.changed.connect(_on_game_state_changed)
	_clean_up_fight()


## So unit se vao tran (chi tinh arena).
func player_count() -> int:
	return BattleRoster.count(arena)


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
	enemy_units = BattleRoster.build_enemy(ZOMBIE, arena, ENEMY_TILES)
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
