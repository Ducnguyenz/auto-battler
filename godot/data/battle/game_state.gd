class_name GameState
extends Resource
## Trang thai tong cua van: chuan bi (mua / xep quan) hoac dang danh.
##
## Dung chung 1 resource cho UnitMover / UnitSpawner (va battle sau nay) de
## tat ca doc cung 1 phase. Khong phai node, khong chay moi frame.

enum Phase {
	PREPARATION,
	BATTLE,
}

## Ket qua cua 1 tran dau (chuan TFT).
enum BattleResult {
	NONE,
	VICTORY,
	DEFEAT,
	DRAW,
}

@export var current_phase: Phase = Phase.PREPARATION:
	set(value):
		if current_phase == value:
			return
		current_phase = value
		changed.emit()

## Ket qua tran dau gan nhat. UI ket qua, he thong kinh te, va quest doc tu day.
@export var last_battle_result: BattleResult = BattleResult.NONE:
	set(value):
		if last_battle_result == value:
			return
		last_battle_result = value
		changed.emit()

## Tong so tran da dien ra trong van choi.
@export var battle_count := 0

## Chuoi thang / thua hien tai (> 0: thang lien tiep, < 0: thua lien tiep, 0: chua co).
@export var streak := 0
