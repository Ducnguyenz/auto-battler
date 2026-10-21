class_name TeamSizeUI
extends PanelContainer
## Hien so unit dang co tren arena / gioi han theo level (giong ep12).
## Canh bao khi so unit vuot qua level hien tai.

@export var player_stats: PlayerStats
@export var arena_grid: UnitGrid

@onready var unit_counter: Label = %UnitCounter
@onready var too_many_units_icon: TextureRect = %TooManyUnitsIcon


func _ready() -> void:
	if player_stats != null:
		player_stats.changed.connect(_update_team_size)
	if arena_grid != null:
		arena_grid.unit_grid_changed.connect(_update_team_size)
	_update_team_size()


func _update_team_size() -> void:
	if player_stats == null or arena_grid == null:
		return
	var units_used := arena_grid.get_all_units().size()
	unit_counter.text = "%d/%d" % [units_used, player_stats.level]
	too_many_units_icon.visible = units_used > player_stats.level
