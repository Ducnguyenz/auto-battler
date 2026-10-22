class_name TeamSizeUI
extends PanelContainer
## Hien so unit dang co tren arena / gioi han theo level (giong ep12).
## Canh bao khi so unit vuot qua level hien tai.
## Trong tran, arena bi tam go khoi luoi nen dem qua BattleHandler.player_units
## de khong bi tut ve 0.

@export var player_stats: PlayerStats
@export var arena_grid: UnitGrid
## Doc so unit tu handler khi dang danh: arena da bi tam go khoi luoi nen
## khong the dem qua arena_grid (se ra 0).
@export var battle_handler: BattleHandler

@onready var unit_counter: Label = %UnitCounter
@onready var too_many_units_icon: TextureRect = %TooManyUnitsIcon


func _ready() -> void:
	if battle_handler == null:
		var root := get_tree().current_scene
		if root != null:
			battle_handler = root.find_child("BattleHandler", true, false) as BattleHandler
	if player_stats != null:
		player_stats.changed.connect(_update_team_size)
	if arena_grid != null:
		arena_grid.unit_grid_changed.connect(_update_team_size)
	if battle_handler != null:
		if battle_handler.game_state != null \
				and not battle_handler.game_state.changed.is_connected(_update_team_size):
			battle_handler.game_state.changed.connect(_update_team_size)
		if not battle_handler.units_changed.is_connected(_update_team_size):
			battle_handler.units_changed.connect(_update_team_size)
	_update_team_size()


func _update_team_size() -> void:
	if player_stats == null:
		return
	var units_used := combatant_count()
	unit_counter.text = "%d/%d" % [units_used, player_stats.level]
	too_many_units_icon.visible = units_used > player_stats.level


## So unit cua doi hinh o thoi diem hien tai (chuan bi hoac dang danh).
func combatant_count() -> int:
	if battle_handler != null:
		return battle_handler.player_count()
	if arena_grid != null:
		return arena_grid.get_all_units().size()
	return 0
