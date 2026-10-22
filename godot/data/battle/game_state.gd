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

@export var current_phase: Phase = Phase.PREPARATION:
	set(value):
		if current_phase == value:
			return
		current_phase = value
		changed.emit()
