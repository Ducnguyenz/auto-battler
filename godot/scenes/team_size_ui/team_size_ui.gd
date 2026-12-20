class_name TeamSizeUI
extends PanelContainer
## Hiện số unit đang có trên arena / giới hạn theo level. Cảnh báo khi số unit vượt quá level hiện tại.
## Trong trận, arena bị tạm gỡ khỏi lưới nên đếm qua BattleHandler.player_units để không bị tụt về 0.

## Chỉ số người chơi để lấy level làm giới hạn đội hình.
@export var player_stats: PlayerStats
## Lưới arena để đếm unit ngoài trận.
@export var arena_grid: UnitGrid
## Đọc số unit từ handler khi đang đánh: arena đã bị tạm gỡ khỏi lưới nên
## không thể đếm qua arena_grid (sẽ ra 0).
@export var battle_handler: BattleHandler

@onready var unit_counter: Label = %UnitCounter
@onready var too_many_units_icon: TextureRect = %TooManyUnitsIcon


## Tự tìm handler nếu chưa gán và nối các tín hiệu cập nhật.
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


## Cập nhật nhãn số unit/giới hạn và icon cảnh báo vượt giới hạn.
func _update_team_size() -> void:
	if player_stats == null:
		return
	var units_used := combatant_count()
	unit_counter.text = "%d/%d" % [units_used, player_stats.level]
	too_many_units_icon.visible = units_used > player_stats.level


## Số unit của đội hình ở thời điểm hiện tại (chuẩn bị hoặc đang đánh).
func combatant_count() -> int:
	if battle_handler != null:
		return battle_handler.player_count()
	if arena_grid != null:
		return arena_grid.get_all_units().size()
	return 0
