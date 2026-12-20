class_name GameState
extends Resource
## Trạng thái tổng của ván: chuẩn bị hoặc đang đánh.
##
## Dùng chung một resource cho UnitMover/UnitSpawner để mọi hệ thống đọc cùng một phase. Không phải node, không chạy mỗi frame.

enum Phase {
	PREPARATION,
	BATTLE,
}

## Kết quả một trận đấu.
enum BattleResult {
	NONE,
	VICTORY,
	DEFEAT,
	DRAW,
}

## Phase hiện tại của ván (chuẩn bị hoặc đang đánh).
@export var current_phase: Phase = Phase.PREPARATION:
	set(value):
		if current_phase == value:
			return
		current_phase = value
		changed.emit()

## Kết quả trận đấu gần nhất. UI kết quả, kinh tế và quest đọc từ đây.
@export var last_battle_result: BattleResult = BattleResult.NONE:
	set(value):
		if last_battle_result == value:
			return
		last_battle_result = value
		changed.emit()

## Tổng số trận đã diễn ra trong ván chơi.
@export var battle_count := 0

## Chuỗi thắng/thua hiện tại (> 0 thắng liên tiếp, < 0 thua liên tiếp, 0 chưa có).
@export var streak := 0
