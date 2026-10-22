class_name BattleSim
extends RefCounted
## Tick tran o muc DU LIEU: chon target, chon slot dung danh, di chuyen, doi anim.
##
## KHONG tao node cho unit. Moi thu nam trong BattleUnitData; BattleField chi
## doc lai pos/anim de ve MultiMesh. Pham vi hien tai: moi co di chuyen, chua tru
## HP / chua danh that. Khi unit da o trong tam danh cua target thi dung lai.
##
## Cac action (move / target / arrive) duoc gom vao pending_actions de BattleLog
## ghi ra JSONL. Khi log tat, mang nay van duoc day nhung khong ghi file.
##
## CHONG DI LOAN (di tien-lui, doi huong lien tuc):
##   - Moi unit "cam" 1 plan: (target, slot, path). Chi tim lai khi plan hong
##     (slot bi nguoi khac chiem, target di xa, bi chan lau), khong tim moi tick.
##   - Slot duoc CLAIM: 2 unit khong cung chay toi 1 o; het slot -> doi target.
##   - Target STICKY (xem BattleNavigation.STICKY_COST).
##   - Khong quay lai o vua roi, tru khi khong con duong nao khac.
##   - Bi chan thi DOI 0.25s roi moi tim duong vong, khong lach qua lach lai.
##   - Thu tu cap nhat unit xoay vong moi tick -> khong phe/hang nao luon duoc di truoc.

const MOVE_TILES_PER_SEC := 3.0
## Bi unit khac chan lien tuc bao lau thi moi tim duong vong.
const BLOCKED_REPLAN_SECONDS := 0.25
## Khong co duong toi ai: bao lau thu lai.
const NO_PATH_RETRY_SECONDS := 0.4
## Tam danh (so o). Sau nay doc tu stats cua tung unit qua _range_of().
const ATTACK_RANGE := 1
## false = di 4 huong; true = di 8 huong (khong cat goc).
const MOVE_DIAGONAL := false
## false = chi danh o ke (tren/duoi/trai/phai), cheo KHONG danh; true = ca 8 o.
const ATTACK_DIAGONAL := false

var grid: BattleGrid
var nav := BattleNavigation.new()
var units: Array[BattleUnitData] = []
var running := false
var time := 0.0
## Cac action phat sinh tu lan consume_actions() truoc.
var pending_actions: Array[Dictionary] = []

## o -> unit dang chiem (gom o hien tai + o dang di toi). Dung lai moi tick.
var _occ: Dictionary = {}
## slot dung danh -> unit dang chay toi / dung o do.
var _claims: Dictionary = {}
## unit -> slot dich hien tai.
var _goal: Dictionary = {}
## unit -> o vua roi (de khong quay dau).
var _last_tile: Dictionary = {}
## unit -> thoi diem bat dau bi chan.
var _blocked_since: Dictionary = {}
## unit -> khong tim lai truoc thoi diem nay (khi khong co duong).
var _retry_at: Dictionary = {}
## Tap unit hop le (tra cuu nhanh thay cho units.has()).
var _alive: Dictionary = {}
var _rr := 0


func setup(p_grid: BattleGrid, p_units: Array[BattleUnitData]) -> void:
	grid = p_grid
	nav.setup(grid, MOVE_DIAGONAL, ATTACK_DIAGONAL)
	units.clear()
	units.append_array(p_units)
	time = 0.0
	pending_actions.clear()
	_clear_plans()
	if grid == null or not grid.is_valid():
		running = false
		return
	for data: BattleUnitData in units:
		if data == null:
			continue
		if not grid.is_in_bounds(data.tile):
			data.tile = grid.to_tile(data.pos)
		data.home_tile = data.tile
		data.pos = grid.to_world(data.tile)
		data.moving = false
		data.move_tile = data.tile
		data.move_t = 0.0
		data.move_duration = 0.0
		data.path.clear()
		data.target = null
		data.anim = "idle"
		if data.speed_tiles <= 0.0:
			data.speed_tiles = MOVE_TILES_PER_SEC
	_rebuild_alive()
	running = true


## Cap nhat danh sach khi 1 phe bi xoa / khi tran ket thuc. Khong snap lai vi
## unit dang o giua 2 o.
func set_units(p_units: Array[BattleUnitData]) -> void:
	units.clear()
	units.append_array(p_units)
	_clear_plans()
	if grid == null or not grid.is_valid():
		running = false
		return
	for data: BattleUnitData in units:
		if data == null:
			continue
		if not grid.is_in_bounds(data.tile):
			data.tile = grid.to_tile(data.pos)
		data.target = null
		data.path.clear()
		if data.moving:
			data.moving = false
			data.pos = grid.to_world(data.tile)
			data.anim = "idle"
	_rebuild_alive()
	running = true


func stop() -> void:
	running = false
	for data: BattleUnitData in units:
		if data != null:
			data.moving = false
			data.anim = "idle"


func tick(delta: float) -> void:
	if not running or grid == null or not grid.is_valid():
		return
	time += delta

	# 1) Tien cac unit dang di. Chi doi tile khi toi noi.
	for data: BattleUnitData in units:
		if data == null or not data.moving:
			continue
		if data.tick_move(delta):
			_last_tile[data] = data.move_from_tile
			# path[0] la o vua roi -> bo, path[0] moi = o hien tai.
			if not data.path.is_empty() and data.path[0] == data.move_from_tile:
				data.path.remove_at(0)
			data.anim = "idle"
			_add_action("arrive", data, data.move_from_tile, data.move_tile)

	# 2) Chiem cho lai tu dau tick (unit vua toi noi da doi o).
	_rebuild_occupancy()

	# 3) Unit dung yen: giu / theo plan / tim plan moi. Xoay vong thu tu cho cong bang.
	var n := units.size()
	if n == 0:
		return
	_rr = (_rr + 1) % n
	for i in n:
		var data := units[(i + _rr) % n]
		if data == null or data.moving:
			continue
		_update_idle_unit(data)


func consume_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(pending_actions)
	pending_actions.clear()
	return out


# ---------------------------------------------------------------------------
# Quyet dinh cua 1 unit dang dung yen
# ---------------------------------------------------------------------------
func _update_idle_unit(data: BattleUnitData) -> void:
	var rng := _range_of(data)

	# 1) Da trong tam danh cua target hien tai -> dung lai (sau nay: danh).
	if _is_valid_target(data, data.target) \
			and nav.in_attack_range(data.tile, data.target.tile, rng):
		_hold(data)
		return

	# 2) Co ke dich nao khac dang o trong tam danh -> danh luon, khong can di.
	var adjacent := _enemy_in_range(data, rng)
	if adjacent != null:
		_set_target(data, adjacent)
		_hold(data)
		return

	# 3) Dang co plan hop le -> di tiep.
	if _follow_plan(data, rng):
		return

	# 4) Plan hong / chua co -> tim lai (co gian cach khi khong co duong).
	if time < float(_retry_at.get(data, 0.0)):
		data.anim = "idle"
		return
	_replan(data, rng)


## Tim (target, slot, path) moi.
func _replan(data: BattleUnitData, rng: int) -> void:
	_release(data)
	nav.rebuild(_occ, data)
	var avoid: Vector2i = _last_tile.get(data, Vector2i(-1, -1))
	var plan := nav.plan(data, units, _claims, Callable(self, "_anchor_of"),
		data.target, rng, avoid)
	if plan.is_empty():
		data.path.clear()
		data.anim = "idle"
		_retry_at[data] = time + NO_PATH_RETRY_SECONDS
		return

	_retry_at.erase(data)
	_blocked_since.erase(data)
	_set_target(data, plan["target"])
	var slot: Vector2i = plan["slot"]
	_claims[slot] = data
	_goal[data] = slot
	data.path = plan["path"]
	if not _follow_plan(data, rng):
		data.anim = "idle"


## Di tiep theo path da cam. Tra ve false khi plan khong con dung (can tim lai).
func _follow_plan(data: BattleUnitData, rng: int) -> bool:
	if not _goal.has(data):
		return false
	var slot: Vector2i = _goal[data]
	var target := data.target
	if not _is_valid_target(data, target) or _claims.get(slot) != data:
		return false
	# Target da di xa khoi slot -> slot khong con danh duoc target nua.
	if not nav.in_attack_range(slot, _anchor_of(target), rng):
		return false
	if data.path.size() < 2 or data.path[0] != data.tile:
		return false

	var next_tile := data.path[1]
	if _step_blocked(data, next_tile):
		if not _blocked_since.has(data):
			_blocked_since[data] = time
		if time - float(_blocked_since[data]) >= BLOCKED_REPLAN_SECONDS:
			_blocked_since.erase(data)
			return false
		data.anim = "idle"
		return true   # doi 1 chut, chua tim duong vong

	_blocked_since.erase(data)
	_start_move(data, next_tile)
	return true


## O ke tiep dang co unit khac (hoac di cheo bi ket goc).
func _step_blocked(data: BattleUnitData, next_tile: Vector2i) -> bool:
	if not grid.is_in_bounds(next_tile):
		return true
	var holder: Variant = _occ.get(next_tile)
	if holder != null and holder != data:
		return true
	var step := next_tile - data.tile
	if step.x != 0 and step.y != 0:
		for side: Vector2i in [Vector2i(next_tile.x, data.tile.y), Vector2i(data.tile.x, next_tile.y)]:
			var h: Variant = _occ.get(side)
			if h != null and h != data:
				return true
	return false


func _start_move(data: BattleUnitData, next_tile: Vector2i) -> void:
	var speed := maxf(data.speed_tiles, 0.1)
	data.start_move(next_tile, grid.to_world(next_tile), 1.0 / speed)
	if next_tile.x < data.tile.x:
		data.flip = true
	elif next_tile.x > data.tile.x:
		data.flip = false
	data.anim = "run"
	_occ[next_tile] = data
	_add_action("move", data, data.tile, next_tile)


## Dung yen o cho hien tai de danh: nha slot da claim, bo path.
func _hold(data: BattleUnitData) -> void:
	_release(data)
	_blocked_since.erase(data)
	data.path.clear()
	data.anim = "idle"


# ---------------------------------------------------------------------------
# Target / claim
# ---------------------------------------------------------------------------
func _set_target(data: BattleUnitData, target: BattleUnitData) -> void:
	if data.target == target:
		return
	data.target = target
	if target != null:
		_add_action("target", data, data.tile, target.tile)


func _is_valid_target(data: BattleUnitData, target: BattleUnitData) -> bool:
	return target != null and _alive.has(target) and target.team != data.team


func _enemy_in_range(data: BattleUnitData, rng: int) -> BattleUnitData:
	var best: BattleUnitData = null
	for other: BattleUnitData in units:
		if other == null or other == data or other.team == data.team:
			continue
		if not nav.in_attack_range(data.tile, other.tile, rng):
			continue
		if best == null or other.id < best.id:
			best = other
	return best


## O target dang huong toi: dang di thi la o dich, khong thi la o hien tai.
func _anchor_of(unit: BattleUnitData) -> Vector2i:
	return unit.move_tile if unit.moving else unit.tile


func _release(data: BattleUnitData) -> void:
	if _goal.has(data):
		var slot: Vector2i = _goal[data]
		if _claims.get(slot) == data:
			_claims.erase(slot)
		_goal.erase(data)


func _range_of(_data: BattleUnitData) -> int:
	return ATTACK_RANGE


# ---------------------------------------------------------------------------
# Trang thai chung
# ---------------------------------------------------------------------------
func _rebuild_occupancy() -> void:
	_occ.clear()
	for data: BattleUnitData in units:
		if data == null:
			continue
		_occ[data.tile] = data
		if data.moving:
			_occ[data.move_tile] = data


func _rebuild_alive() -> void:
	_alive.clear()
	for data: BattleUnitData in units:
		if data != null:
			_alive[data] = true


func _clear_plans() -> void:
	_occ.clear()
	_claims.clear()
	_goal.clear()
	_last_tile.clear()
	_blocked_since.clear()
	_retry_at.clear()
	_alive.clear()
	_rr = 0


func _add_action(kind: String, data: BattleUnitData, from_tile: Vector2i,
		to_tile: Vector2i) -> void:
	if data == null:
		return
	pending_actions.append({
		"type": kind,
		"t": snappedf(time, 0.001),
		"unit": data.id,
		"from": [from_tile.x, from_tile.y],
		"to": [to_tile.x, to_tile.y],
		"target": data.target.id if data.target != null else -1,
	})
