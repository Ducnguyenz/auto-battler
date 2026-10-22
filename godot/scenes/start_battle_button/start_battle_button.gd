class_name StartBattleButton
extends Button
## Nut bat dau tran. Chi doi GameState sang BATTLE; BattleHandler lo phan con lai.
##
## Duoc HudBootstrap gan vao HUD luc chay (khong sua arena.tscn). So unit tinh
## theo arena; neu con cho, BattleHandler se keo them tu bench luc bat dau tran.

@export var game_state: GameState
@export var player_stats: PlayerStats
@export var arena_grid: UnitGrid
@export var battle_handler: BattleHandler


func _ready() -> void:
	pressed.connect(_on_pressed)
	if player_stats != null:
		player_stats.changed.connect(_update)
	if arena_grid != null:
		arena_grid.unit_grid_changed.connect(_update)
	if game_state != null:
		game_state.changed.connect(_update)
	_update()


func _update() -> void:
	if game_state == null:
		disabled = true
		return
	var units := _battle_unit_count()
	var is_battling := game_state.current_phase == GameState.Phase.BATTLE
	disabled = is_battling or units == 0 or (player_stats != null and units > player_stats.level)
	modulate.a = 0.5 if disabled else 1.0


func _on_pressed() -> void:
	if game_state == null or game_state.current_phase == GameState.Phase.BATTLE:
		return
	if _battle_unit_count() == 0:
		print("StartBattleButton: khong co unit nao de bat dau tran.")
		return
	game_state.current_phase = GameState.Phase.BATTLE


func _battle_unit_count() -> int:
	if battle_handler != null:
		return battle_handler.player_count()
	if arena_grid != null:
		return arena_grid.get_all_units().size()
	return 0
