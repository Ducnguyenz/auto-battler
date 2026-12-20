class_name StartBattleButton
extends Button
## Nút bắt đầu trận. Chỉ đổi GameState sang BATTLE; BattleHandler lo phần còn lại.
## Được HudBootstrap gắn vào HUD lúc chạy (không sửa arena.tscn). Số unit tính theo arena; nếu còn chỗ, BattleHandler sẽ kéo thêm từ bench lúc bắt đầu trận.

## Trạng thái ván đấu để chuyển sang BATTLE.
@export var game_state: GameState
## Chỉ số người chơi.
@export var player_stats: PlayerStats
## Lưới arena để đếm unit đang có.
@export var arena_grid: UnitGrid
## Handler trận đấu nhận lệnh bắt đầu. Để trống thì tự tìm.
@export var battle_handler: BattleHandler


## Nối tín hiệu bấm và cập nhật trạng thái bật/tắt theo phase.
func _ready() -> void:
	pressed.connect(_on_pressed)
	if player_stats != null:
		player_stats.changed.connect(_update)
	if arena_grid != null:
		arena_grid.unit_grid_changed.connect(_update)
	if game_state != null:
		game_state.changed.connect(_update)
	_update()


## Cập nhật nút theo phase hiện tại (đã vào trận thì vô hiệu hoá).
func _update() -> void:
	if game_state == null:
		disabled = true
		return
	var units := _battle_unit_count()
	var is_battling := game_state.current_phase == GameState.Phase.BATTLE
	disabled = is_battling or units == 0 or (player_stats != null and units > player_stats.level)
	modulate.a = 0.5 if disabled else 1.0


## Bấm nút: chuyển ván sang BATTLE nếu đang ở chuẩn bị.
func _on_pressed() -> void:
	if game_state == null or game_state.current_phase == GameState.Phase.BATTLE:
		return
	if _battle_unit_count() == 0:
		print("StartBattleButton: khong co unit nao de bat dau tran.")
		return
	game_state.current_phase = GameState.Phase.BATTLE


## Số unit của người chơi đang có trên arena/trong trận.
func _battle_unit_count() -> int:
	if battle_handler != null:
		return battle_handler.player_count()
	if arena_grid != null:
		return arena_grid.get_all_units().size()
	return 0
