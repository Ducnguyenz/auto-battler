class_name BattleUnitData
extends RefCounted
## Du lieu cua 1 unit TRONG TRAN. Khong phai node, khong co _process rieng.
##
## Unit truoc tran la UnitRec (components/unit_rec.gd). Khi bat dau tran chi
## copy du lieu can thiet sang day; BattleSim (sau nay) se tick tat ca cung luc,
## con BattleField se ve tat ca bang MultiMesh/shader.
##
## Cac field chien dau (hp, attack, target, state...) se duoc them o buoc sau,
## khi lam battle loop. Hien tai chi giu phan dinh danh + vi tri + animation.

var stats: UnitStats
var team: UnitStats.Team = UnitStats.Team.PLAYER

## Vi tri the gioi luc bat dau tran (pixel).
var pos := Vector2.ZERO
## Trang thai hien thi ban dau; BattleField se doi khi co logic.
var anim := "idle"
var anim_frame := 0
var flip := false
var phase := 0.0

## Chi so instance trong mesh cua BattleField (field cap nhat khi ve).
var slot := -1


func _init(p_stats: UnitStats = null, p_team: UnitStats.Team = UnitStats.Team.PLAYER) -> void:
	# Moi unit trong tran co ban sao stats rieng de tran khong sua resource goc
	# (cung ly do UnitRec duplicate stats).
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	team = p_team
