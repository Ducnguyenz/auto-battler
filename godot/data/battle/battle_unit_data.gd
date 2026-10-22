class_name BattleUnitData
extends RefCounted
## Du lieu cua 1 unit TRONG TRAN. Khong phai node, khong co _process rieng.
##
## Unit truoc tran la UnitRec (components/unit_rec.gd). Khi bat dau tran chi
## copy du lieu can thiet sang day; BattleSim tick tat ca cung luc,
## con BattleField ve tat ca bang MultiMesh/shader.
##
## Cac field chien dau that (attack, cooldown, damage...) se duoc them o buoc
## sau. Hien tai co: dinh danh, o tren battle grid, vi tri, target, path,
## animation va trang thai di chuyen noi suy.

var stats: UnitStats
var team: UnitStats.Team = UnitStats.Team.PLAYER

## ID duy nhat trong tran (lay tu UnitRec.id, enemy duoc cap rieng).
var id := 0

## Vi tri the gioi (pixel). BattleField ve theo truong nay moi frame.
var pos := Vector2.ZERO
## O tren BATTLE GRID CHUNG 16x14, khong phai toa do local cua 1 san.
var tile := Vector2i(-1, -1)
## O luc bat dau tran (dung cho log / doi chieu, khong phai o restore).
var home_tile := Vector2i(-1, -1)

## Target hien tai (data-only). Null = chua co target.
var target: BattleUnitData
## Path A* gan nhat, phan tu dau la o hien tai. Chu yeu de debug / log.
var path: Array[Vector2i] = []

## Trang thai di chuyen noi suy giua 2 tam o.
var moving := false
var move_from := Vector2.ZERO
var move_to := Vector2.ZERO
var move_from_tile := Vector2i(-1, -1)
var move_tile := Vector2i(-1, -1)
var move_t := 0.0
var move_duration := 0.0
## Toc do di chuyen tinh theo so o / giay (BattleSim gan khi setup).
var speed_tiles := 3.0

## Trang thai hien thi ban dau; BattleField se doi khi co logic.
var anim := "idle"
var anim_frame := 0
var flip := false
var phase := 0.0

## Thanh HP/mana/stamina (cung don vi 0..100 voi UnitRec).
var hp := 67.0
var hp_max := 100.0
var mp := 45.0
var mp_max := 100.0
var stamina := 100.0
var stamina_max := 100.0

## Chi so instance trong mesh cua BattleField (field cap nhat khi ve).
var slot := -1


func _init(p_stats: UnitStats = null, p_team: UnitStats.Team = UnitStats.Team.PLAYER) -> void:
	# Moi unit trong tran co ban sao stats rieng de tran khong sua resource goc
	# (cung ly do UnitRec duplicate stats).
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	team = p_team


func hp_ratio() -> float:
	return clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)


func mp_ratio() -> float:
	return clampf(mp / maxf(mp_max, 0.001), 0.0, 1.0)


func stamina_ratio() -> float:
	return clampf(stamina / maxf(stamina_max, 0.001), 0.0, 1.0)


## Bat dau di tu `pos` hien tai toi tam o `next_tile`.
## Khong doi `tile` ngay: chi doi khi tick_move() toi noi, de occupancy / A*
## van thay unit o o cu trong luc dang di.
func start_move(next_tile: Vector2i, world_to: Vector2, duration: float) -> void:
	move_from = pos
	move_to = world_to
	move_from_tile = tile
	move_tile = next_tile
	move_t = 0.0
	move_duration = maxf(duration, 0.0001)
	moving = true


## Tick di chuyen. Tra ve true khi vua toi o dich.
func tick_move(delta: float) -> bool:
	if not moving:
		return false
	move_t = minf(1.0, move_t + delta / move_duration)
	pos = move_from.lerp(move_to, move_t)
	if move_t >= 1.0:
		moving = false
		pos = move_to
		tile = move_tile
		return true
	return false
